extends SceneTree
## Schreibt Aufbauten (Teil + Lenkung + Federung) als Netze heraus; tools/teile_stoss.py sucht darin Durchdringungen und schwebende Teile.
##   godot --headless --path game --script res://dev/teile_stoss.gd -- --out=/pfad/ordner [--bike=s51] [--nur=tacho,deko] [--mit=lenker:stummel,gepaeck:koffer] [--teile=verkleidung:vkl_voll,lenker:len_tief]  (Teil-ids aus dem Katalog, auch mit eigenem Modell)
const SLOTS := {kennzeichen = ["kurz", "seitlich", "heck", "stock"], ruecklicht = ["eckig", "led"], blinker = ["mini", "lauflicht"], gepaeck = ["sissybar", "koffer", "lieferbox"], verkleidung = ["windschild", "cockpit", "voll", "bugspoiler"], spoiler = ["klein", "riesig"],
	griffe = ["sport", "chrom"], fussrasten = ["alu", "renn"], buegel = ["chrom"], tacho = ["digital", "drehzahl"], deko = ["fuchsschwanz", "fahne", "antenne", "wuerfel"], extra = ["turbo", "duese", "sprung"]}
## Stellungen: Lenkung (rad), Einfederung vorn, hinten (m)
const LAGEN := [["ruhe", 0.0, .03, .03], ["links", .62, .03, .03], ["rechts", -.62, .03, .03], ["tief", 0.0, .115, .10], ["frei", 0.0, 0.0, 0.0], ["tief_l", .45, .095, .08], ["tief_r", -.45, .095, .08]]
var _netze := {}; var _d: FileAccess; var _l := []

func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out := str(a.out); DirAccess.make_dir_recursive_absolute(out); _d = FileAccess.open(out + "/netze.bin", FileAccess.WRITE); var bike := str(a.get("bike", "s51")); var mit := {}
	for q: String in str(a.get("mit", "")).split(",", false): mit[q.get_slice(":", 0)] = q.get_slice(":", 1)
	var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); root.add_child(v); var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); var auf := []
	var liste := {}
	for q: String in str(a.get("teile", "")).split(",", false): liste.get_or_add(q.get_slice(":", 0), []).append(q.get_slice(":", 1))
	if liste.is_empty(): liste = SLOTS
	for s: String in liste:
		if a.has("nur") and not s in str(a.nur).split(","): continue
		for x: String in liste[s]:
			var t := mit.duplicate(); t[s] = x; v.setup(bike, {parts = t, kennzeichen = {text = "071 ZWT", farbe = "blau"}}); await process_frame
			for l: Array in LAGEN:
				st.steer = l[1]; st.susp_f = l[2]; st.susp_r = l[3]; st.engine_on = false
				for i in 3: v.update_state(st, .001)
				v.parken(false); for i in 40: v._klappen(.05)
				v.model.transform = Transform3D(); auf.append({slot = s, teil = x, lage = l[0], netze = _sammeln(v, s, x)})
	_d.close(); var f := FileAccess.open(out + "/aufbauten.json", FileAccess.WRITE); f.store_string(JSON.stringify({netze = _l, aufbauten = auf})); f.close(); print(auf.size(), " Aufbauten, ", _l.size(), " Netze"); quit()

func _sammeln(v: Node3D, slot: String, id := "") -> Array:
	var r := []; var teile: Array = v.anbau.teile(slot) if v.anbau else []
	for n: Node in v.model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D; if not mi.is_visible_in_tree() or mi.mesh == null: continue
		var eigen := false; var p: Node = mi
		while p != null and p != v.model:
			if p in teile or (id != "" and String(p.name).begins_with(slot + "__" + id)): eigen = true
			p = p.get_parent()
		if String(mi.name).contains("flamme") or String(mi.name).contains("nadel"): continue
		var t := v.global_transform.affine_inverse() * mi.global_transform; var k := mi.mesh.get_instance_id()
		if not _netze.has(k): _netze[k] = _l.size(); _schreiben(mi.mesh)
		r.append({name = String(mi.name), netz = _netze[k], eigen = eigen, t = [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]})
	return r

func _schreiben(m: Mesh) -> void:
	var fl := []
	for i in m.get_surface_count():
		var ar := m.surface_get_arrays(i); var ve: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]; var q := m.surface_get_material(i)
		fl.append({v = [_d.get_position(), ve.size()], i = [_d.get_position() + ve.size() * 12, ix.size()], stoff = String(q.resource_name) if q else ""}); _d.store_buffer(ve.to_byte_array()); _d.store_buffer(ix.to_byte_array())
	_l.append(fl)
