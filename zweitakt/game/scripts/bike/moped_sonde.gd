extends Node3D
## SPIEGELUNG fuer das Moped des Spielers: Umgebung (Haeuser, Baeume, Strasse, Laternen) im Lack und im Chrom statt nur Himmel.
## Zwei Sonden im Wechsel: die obere (A, kleiner, wird vom Renderer zuerst gemischt) blendet ueber blend_distance ein und aus, die untere (B) liegt darunter.
## Neu aufgenommen wird immer nur die gerade unsichtbare Sonde, danach weich uebergeblendet. blend_distance aendern loest keine neue Aufnahme aus.
## Kleine Raumsonden (Garage, Laden, Wahrzeichen) gewinnen von selbst. Stufe "niedrig": aus, dann spiegelt nur der Himmel.
## Das eigene Moped samt Fahrer liegt nur auf EBENE (nicht in der Aufnahme), Sonden wirken nur auf EBENE.
## Einbau: bike_visual.gd legt den Knoten an, sobald das Modell zum Spieler gehoert.
const EBENE := 1 << 11
const GRAS := 1 << 12                                            ## Halme (world/nature.gd GRAS_EBENE): in der Spiegelung nie zu sehen, kosten aber sechsmal Zeichnen je Aufnahme
const STUFE := {mittel = [70.0, 3.2, 14.0, 9.0], hoch = [110.0, 2.2, 9.0, 6.0], ultra = [180.0, 1.3, 6.0, 4.0]}   ## Sicht m, Mindestabstand s, Weg m, LOD-Grobheit
const HALB := Vector3(60, 34, 60); const RAND := 7.0            ## halbe Kastengroesse; das Moped sitzt RAND m ueber der Unterkante: Gewicht = (RAND / blend_distance)^2
const MITTE_H := .75                                             ## Aufnahmepunkt ueber der Strasse
const AUFBAU := 14                                               ## Bilder, bis eine Aufnahme samt Rauheitsstufen fertig ist
var ziel: Node3D; var _spiel: Node
var aufnahmen := 0                                               ## Zaehler (Messung)
var _p: Array[ReflectionProbe] = []; var _oben := 0.0; var _soll := 0.0; var _warte := 0; var _seit := 99.0; var _ort := Vector3(1e9, 0, 0); var _stunde := -9.0; var _neu := true; var _an := false; var _cfg: Array = STUFE.hoch

func _ready() -> void:
	top_level = true; global_transform = Transform3D(); process_priority = 50
	for i in 2:
		var s := ReflectionProbe.new(); s.name = "Sonde%s" % ["B", "A"][i]; s.size = HALB * (2.0 if i == 0 else 1.96); s.update_mode = ReflectionProbe.UPDATE_ONCE; s.enable_shadows = false; s.box_projection = false; s.interior = false
		s.ambient_mode = ReflectionProbe.AMBIENT_DISABLED; s.cull_mask = 0xFFFFF & ~EBENE & ~GRAS; s.reflection_mask = EBENE; s.blend_distance = 0.0 if i == 0 else HALB.y; s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; s.visible = false; add_child(s); _p.append(s)
	_spiel = get_node_or_null("/root/Game"); var ev := get_node_or_null("/root/Events")                   # nicht ueber die Namen: Pruefskripte laden diese Datei, bevor es sie gibt
	if ev: ev.graphics_changed.connect(_stufe); ev.weather_changed.connect(func(_k: String) -> void: _neu = true)
	_stufe(str(_spiel.settings.get("preset", "hoch")) if _spiel else "hoch")

func _stufe(p: String) -> void:
	_an = STUFE.has(p); _cfg = STUFE.get(p, STUFE.hoch); _neu = true
	for s in _p:
		s.max_distance = _cfg[0]; s.mesh_lod_threshold = _cfg[3]
		if not _an: s.visible = false
	if not _an: _ort = Vector3(1e9, 0, 0); _oben = 0.0; _soll = 0.0; _warte = 0

## Eigenes Moped und Fahrer aus der Aufnahme nehmen (auch spaeter angebaute Teile)
func _ebene_setzen() -> void:
	for n: Node in ziel.find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).layers == 1: (n as GeometryInstance3D).layers = EBENE

func _aufnehmen(s: ReflectionProbe, ort: Vector3) -> void:
	_ebene_setzen(); var h := s.size.y * .5
	s.global_position = ort + Vector3(0, h - RAND, 0); s.origin_offset = Vector3(0, RAND - h + MITTE_H, 0); s.visible = true; s.update_mode = ReflectionProbe.UPDATE_ONCE
	_ort = ort; _seit = 0.0; _neu = false; _warte = AUFBAU; aufnahmen += 1

func _process(dt: float) -> void:
	if not _an or not is_instance_valid(ziel) or not ziel.is_visible_in_tree(): return
	_seit += dt; var ort := ziel.global_position; var st: Variant = ziel.get("st"); var v: Vector3 = st.velocity if st is Object and st.get("velocity") is Vector3 else Vector3.ZERO
	if _ort.x > 1e8: _aufnehmen(_p[0], ort); _oben = 0.0; _soll = 0.0; return                # erste Aufnahme: unten, sofort gueltig
	if _warte > 0:
		_warte -= 1
		if _warte == 0: _soll = 1.0 if _p[1].global_position.distance_squared_to(_ort + Vector3(0, _p[1].size.y * .5 - RAND, 0)) < .01 and _p[1].visible else 0.0
		return
	if _oben != _soll:
		_oben = move_toward(_oben, _soll, dt / .55); var w := maxf(.02, smoothstep(0.0, 1.0, _oben)); _p[1].blend_distance = 1.0 if _oben >= 1.0 else minf(RAND / sqrt(w), HALB.y * .98); return      # voll da: schmaler Rand, damit Gefaelle nichts ausblendet
	var weg := ort.distance_to(_ort); var std := float(_spiel.state.get("hour", 15.0)) if _spiel else 15.0; var hell := absf(std - _stunde) > .12
	if weg > 45.0 and _seit > .4 or _seit > float(_cfg[1]) and (weg > float(_cfg[2]) or _neu or hell and _seit > 6.0):
		_stunde = std; _aufnehmen(_p[1] if _soll < .5 else _p[0], ort + v.limit_length(20.0) * .6)
