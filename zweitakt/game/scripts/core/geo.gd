extends Node
## Autoload "Geo": Heimsheim-Daten. Koordinaten: x = Ost, z = Sued, y = Hoehe (m ueber 380 m NN).
const W := 3072.0
const H := 4096.0
const NX := 1537
const NZ := 2049
var heights: PackedFloat32Array
var map: Dictionary
var buildings: Array            ## data/buildings_meta.json
var _grid := {}                 ## Vector2i(32-m-Zelle) -> PackedInt32Array [road, seg, ...]
var _addr := {}

func _enter_tree() -> void:
	heights = FileAccess.get_file_as_bytes("res://data/height.r32").to_float32_array()
	map = JSON.parse_string(FileAccess.get_file_as_string("res://data/map.json"))
	buildings = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings_meta.json"))
	for ri in map.roads.size():
		var p: Array = map.roads[ri].p
		for s in p.size() - 1:
			var a := node_pos(p[s]); var b := node_pos(p[s + 1]); var n := int(a.distance_to(b) / 16.0) + 1; var last := Vector2i(99999, 0)
			for k in n + 1:
				var c := Vector2i((a.lerp(b, float(k) / n) / 32.0).floor())
				if c == last: continue
				last = c
				if not _grid.has(c): _grid[c] = PackedInt32Array()
				_grid[c].append(ri); _grid[c].append(s)
	for a in map.addr: _addr[(str(a[0]) + " " + str(a[1])).to_lower()] = Vector2(a[2], a[3])

func node_pos(i: int) -> Vector2:
	var n: Array = map.nodes[i]
	return Vector2(n[0], n[1])

## Gelaendehoehe aus DGM1 (ohne Strassen-Aufbau/Bruecken; fuer exakte Fahrbahn: ray_ground)
func height(x: float, z: float) -> float:
	var fx := clampf((x + W * .5) * .5, 0.0, NX - 1.001); var fz := clampf((z + H * .5) * .5, 0.0, NZ - 1.001)
	var i := int(fx); var j := int(fz); var a := fx - i; var b := fz - j; var o := j * NX + i
	return lerpf(lerpf(heights[o], heights[o + 1], a), lerpf(heights[o + NX], heights[o + NX + 1], a), b)

func normal(x: float, z: float, e := 1.0) -> Vector3:
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()

## Echte Oberflaeche (Strasse, Bordstein, Bruecke, Gelaende) per Raycast. {} wenn nichts getroffen.
func ray_ground(world: World3D, x: float, z: float, y_from := 200.0, y_to := -30.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y_from, z), Vector3(x, y_to, z), 1)
	return world.direct_space_state.intersect_ray(q)

## Naechste Strasse: {road:int, seg:int, t:float, dist:float, pos:Vector2, dir:Vector2, name:String} oder {}
func road_near(p: Vector2, max_d := 40.0, filter := Callable()) -> Dictionary:
	var best := {}; var bd := max_d; var r := int(ceil(max_d / 32.0)); var c := Vector2i((p / 32.0).floor())
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			var cell: PackedInt32Array = _grid.get(c + Vector2i(di, dj), PackedInt32Array())
			for k in range(0, cell.size(), 2):
				var ro: Dictionary = map.roads[cell[k]]
				if filter.is_valid() and not filter.call(ro): continue
				var a := node_pos(ro.p[cell[k + 1]]); var b := node_pos(ro.p[cell[k + 1] + 1]); var ab := b - a; var l2 := ab.length_squared()
				if l2 < 0.0001: continue
				var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0); var q := a + ab * t; var d := q.distance_to(p)
				if d < bd: bd = d; best = {road = cell[k], seg = cell[k + 1], t = t, dist = d, pos = q, dir = ab.normalized(), name = ro.get("n", ro.get("r", ""))}
	return best

func street_name(p: Vector2) -> String:
	return road_near(p, 30.0, func(r): return r.has("n")).get("name", "")

func address(s: String) -> Vector2: return _addr.get(s.to_lower(), Vector2.INF)

func poi(part: String) -> Vector2:
	for q in map.pois: if part.to_lower() in str(q[0]).to_lower(): return Vector2(q[2], q[3])
	return Vector2.INF
