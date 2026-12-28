extends Node
## Schrott und Fundstuecke: Jeden Spieltag liegen ein paar alte Teile an Wegraendern, Parkplaetzen und Scheunen. Hinfahren, langsam werden, einpacken, am Wertstoffhof zu Geld machen.
##   tipps() -> [{text, ort: Vector2, umkreis (m), gefunden}]    ungefaehre Stelle fuer Karte und Handy (nie genau)
##   gegend() -> "am Mittelberg"        Suchgegend des Tages
##   dabei() -> [{name, wert}] · wert() -> int · abgeben() -> bool (nur am Wertstoffhof) · HOF: Vector2
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const HOF := Vector2(-162, 429)
const ANZAHL := 8
## name, Wert (Minutenloehne), Modellknoten aus dem S51-Modell oder eigenes Teil, Groesse, Lage
const WERT := 1.12                         ## Minutenloehne-Aufschlag auf alle Funde
const DINGE := [
	["Verrosteter Auspuff", 2.0, "auspuff__stock", 1.0], ["Alter Zylinder", 2.5, "zylinder__stock", 1.0], ["Krummer Lenker", 1.6, "lenker__stock", 1.0], ["Felge mit Moos", 2.3, "felgen__stock__h", 1.0], ["Sitzbank mit Mausnest", 1.6, "sitzbank__stock", 1.0],
	["Scheinwerfer ohne Glas", 1.8, "scheinwerfer__stock", 1.0], ["Federbein", 1.8, "daempfer__stock", 1.0], ["Alu-Felge, fast rund", 3.0, "felgen__alu__h", 1.0], ["Resonanzauspuff mit Loch", 2.9, "auspuff__resonanz", 1.0], ["Vergaser aus dem Bach", 2.4, "vergaser__21", 1.0], ["Reifen, einer von vieren", 1.4, "reifen__gelaende__h", 1.0], ["Kotflügel mit Beule", 1.6, "kotfluegel__stock__h", 1.0]]
const SPRUCH := ["Eingepackt.", "Des isch no gut!", "Dafür gibt es noch was.", "Rostig, aber ganz.", "Liegt hier wohl schon länger."]
const TIPP := {track = "am Feldweg", service = "auf einem Hof oder Parkplatz", residential = "in einer Wohnstraße", tertiary = "am Straßenrand", secondary = "an der Hauptstraße", living_street = "in einer Spielstraße"}
## Hier wird reihum etwas abgestellt (Mitte der Suchgegend)
const ECKEN := {"am Schwalbenweg": Vector2(-500, 1250), "im Gewerbegebiet an der Römerstraße": Vector2(600, -1150), "am Mittelberg": Vector2(-150, -650), "bei der Stadthalle": Vector2(-520, 620), "am Weinberg": Vector2(-450, 1650), "rund um den Sportplatz": Vector2(560, 200),
	"am Bärentalsträßchen": Vector2(-560, -900), "an der Mozartstraße": Vector2(120, 1300), "am Malmsheimer Pfad": Vector2(650, 1200), "am Waldtorweg": Vector2(-150, -1550), "am Reitplatz": Vector2(50, 1700)}
var j: Node
var meldung := ""
var _da := {}; var _t := 0.0; var _hof: Node3D; var _zone := false; var _halt := 0.0
static var _teile := {}

func fach() -> Dictionary: return j.fach("sammeln", {tag = 0, liste = [], sack = [], verdient = 0})
func neu_laden() -> void: _weg(); _streuen()
func neuer_tag(_a: float) -> void: _weg(); _streuen()

func _streuen() -> void:
	var f := fach(); if int(f.tag) == j.tag: return
	f.tag = j.tag; f.liste = []; var r := RandomNumberGenerator.new(); r.seed = hash("schrott%d" % j.tag); var ecken: Array = ECKEN.keys(); f.ecke = ecken[(hash("ecke") + j.tag * 5) % ecken.size()]; var mitte: Vector2 = ECKEN[f.ecke]; var roads: Array = Geo.map.roads; var v := 0
	while (f.liste as Array).size() < ANZAHL and v < 6000:
		v += 1; var ri: int = r.randi() % roads.size(); var ro: Dictionary = roads[ri]
		if not ro.k in ["track", "service", "residential", "tertiary"] or (ro.k == "residential" and r.randf() < .8): continue
		if int(ro.get("pr", 0)) == 1 or int(ro.get("b", 0)) != 0 or int(ro.get("t", 0)) != 0: continue
		var s: int = r.randi() % (ro.p.size() - 1); if not Strecke.im_netz(ri, s): continue
		var a: Vector2 = Geo.node_pos(int(ro.p[s])); var b: Vector2 = Geo.node_pos(int(ro.p[s + 1])); if a.distance_to(b) < 6.0: continue
		var l := Strecke.gleich(Strecke.teil(ri, s), 1.0); var k := clampi(int(l.size() * r.randf_range(.2, .8)), 0, l.size() - 2); var m := l[k]; var d := (l[k + 1] - m).normalized(); var q := m + Vector2(-d.y, d.x) * (float(ro.get("w", 4.0)) * .5 + r.randf_range(.8, 2.4)) * (1.0 if r.randf() < .5 else -1.0)
		if q.distance_to(mitte) > 380.0 + v * .12: continue                                                        # jeden Tag eine andere Ecke, dort liegt alles nah beieinander
		if not j.im_rand(q) or Strecke.im_haus(q, 1.0) or (f.liste as Array).any(func(o: Dictionary): return Vector2(o.ort[0], o.ort[1]).distance_to(q) < 75.0): continue
		var n: Dictionary = Geo.road_near(q, 12.0); if not n.is_empty() and n.road != ri and n.pos.distance_to(q) < float(roads[n.road].get("w", 5.0)) * .5 + .5: continue     # liegt auf einer anderen Strasse
		if absf(Geo.height(q.x, q.y) - Geo.height(m.x, m.y)) > 1.1: continue                                        # Boeschung: nicht erreichbar
		var i := r.randi() % DINGE.size(); f.liste.append({id = i, ort = [snappedf(q.x, .01), snappedf(q.y, .01)], dreh = snappedf(r.randf() * TAU, .01), k = ro.k, wo = _wo(m), weg = false, schatz = r.randf() < .16, um = [snappedf(r.randf_range(-45, 45), .1), snappedf(r.randf_range(-45, 45), .1)]})
	j.melden()

func _wo(p: Vector2) -> String:
	var b := ""; var bd := 420.0
	for q: Array in Geo.map.pois: var e := Vector2(q[2], q[3]).distance_to(p); if e < bd and str(q[0]).length() > 3 and str(q[0]).length() < 26: bd = e; b = str(q[0])
	if b != "": return "in der Nähe von „%s“" % b
	var n := Strecke.naechste(p, 200.0, true); return "Nähe %s" % n.name if str(n.get("name", "")).length() > 4 else "draußen vor dem Ort"

func tipps() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if Game.state.is_empty(): return o
	for q: Dictionary in fach().liste: o.append({text = "Etwas Rostiges %s, %s" % [TIPP.get(q.k, "am Weg"), q.wo], ort = Vector2(q.ort[0] + q.um[0], q.ort[1] + q.um[1]), umkreis = 70.0, gefunden = bool(q.weg)})
	return o
func gegend() -> String: return str(fach().get("ecke", "")) if not Game.state.is_empty() else ""
func dabei() -> Array: return (fach().sack as Array).duplicate(true) if not Game.state.is_empty() else []
func wert() -> int:
	var s := 0; for q: Dictionary in dabei(): s += int(q.wert)
	return s

func abgeben() -> bool:
	var w := wert(); if w <= 0: meldung = "Dein Rucksack ist leer."; Events.toast.emit("Wertstoffhof", "Dein Rucksack ist leer. Such erst Schrott am Wegrand.", "info"); return false
	var n: int = fach().sack.size(); fach().sack = []; fach().verdient = int(fach().verdient) + w; j.konto.buche(w, "Schrott verkauft (%d Teile)" % n, "schrott"); j.gib_ruf(2 * n); j._klang("kasse"); Events.toast.emit("Wertstoffhof: +" + W.geld(w), "%d Teile abgegeben. Metall ist gerade teuer." % n, "money"); Game.save(); j.melden(); return true

func _nimm(i: int) -> void:
	var f := fach(); var q: Dictionary = f.liste[i]; var d: Array = DINGE[int(q.id)]; q.weg = true; var w := W.rund(W.rate(j.level) * float(d[1]) * WERT); j.zaehl("schrott"); if j.tagesauftrag: j.tagesauftrag.melde("schrott")
	if _da.has(i) and is_instance_valid(_da[i]): _da[i].queue_free()
	_da.erase(i); j._klang("teil_einbau")
	if q.schatz:                                                        # seltener Fund: ein echtes Teil, runtergekommen aber brauchbar
		var r := RandomNumberGenerator.new(); r.seed = hash("schatz%d/%d" % [j.tag, i]); var b: String = Game.state.current; var l := W.teile().filter(func(p: Dictionary): return int(p.get("price", 0)) >= 60 and int(p.price) < W.rate(j.level) * 14.0 and int(p.get("level", 1)) <= j.level + 1 and W.passt(p, b) and not Game.state.owned.get(b, {}).has(p.id) and str(p.get("visual", "")) != "")
		if l.size() > 0:
			var p: Dictionary = l[r.randi() % l.size()]; var e: Dictionary = Game.state.owned.get(b, {}); e[p.id] = true; Game.state.owned[b] = e; if j.markt: j.markt._setz_zustand(b, p.id, r.randf_range(.22, .4))
			Events.toast.emit("Schatz gefunden!", "%s. Gebraucht, passt aber an dein Moped." % p.name, "epic"); Game.save(); j.melden(); return
	f.sack.append({name = d[0], wert = w}); Events.toast.emit(d[0], "%s Wert: %s. Verkauf ihn am Wertstoffhof." % [SPRUCH[randi() % SPRUCH.size()], W.geld(w)], "ok"); j.melden()

func takt(dt: float, p: Node3D) -> void:
	var hier: Vector2 = j.ort2(p); var v := absf(p.st.speed); var l: Array = fach().liste; _t -= dt
	if _t <= 0.0:
		_t = .35
		for i in l.size():
			var e := hier.distance_to(Vector2(l[i].ort[0], l[i].ort[1]))
			if l[i].weg: continue
			if e < 140.0 and not _da.has(i): _da[i] = _hinlegen(l[i])
			elif e > 190.0 and _da.has(i):
				if is_instance_valid(_da[i]): _da[i].queue_free()
				_da.erase(i)
	for i in l.size(): if not l[i].weg and v < 5.5 and not p.st.crashed and hier.distance_to(Vector2(l[i].ort[0], l[i].ort[1])) < 3.4: _nimm(i); break
	# Wertstoffhof
	var h := hof_halt(); var e := hier.distance_to(h); var da: bool = e < 5.5 and v < 6.0
	if e < 160.0 and not is_instance_valid(_hof) and not (fach().sack as Array).is_empty() and DisplayServer.get_name() != "headless": _hof = load("res://scripts/jobs/marker.gd").make("schrott", Color("#8fd0ff"), "Wertstoffhof"); _hof.ziel = false; add_child(_hof); _hof.global_position = Vector3(h.x, Strecke.hoehe(h), h.y)
	elif is_instance_valid(_hof) and (e > 200.0 or (fach().sack as Array).is_empty()): _hof.queue_free(); _hof = null
	if da != _zone:
		_zone = da; if da: Events.zone_entered.emit("schrottplatz", {name = "Wertstoffhof", titel = "Wertstoffhof", text = "Schrott abgeben: %s" % W.geld(wert()), aktion = "Abgeben", quelle = "jobs"})
		else: Events.zone_left.emit("schrottplatz")
	_halt = _halt + dt if da and v < 1.5 and wert() > 0 and j.z().lauf.is_empty() else 0.0
	if is_instance_valid(_hof): _hof.fuellung(clampf(_halt / 1.2, 0, 1))
	if _halt > 1.2 or (da and j.taste and wert() > 0): _halt = 0.0; abgeben()

static var _h := Vector2.INF
static func hof_halt() -> Vector2:
	if _h == Vector2.INF: var h := Strecke.halt(HOF, 80.0); _h = h.ort if not h.is_empty() else HOF
	return _h
func _weg() -> void:
	for i: int in _da: if is_instance_valid(_da[i]): _da[i].queue_free()
	_da.clear(); if is_instance_valid(_hof): _hof.queue_free()
	_hof = null

## Echte Teile aus dem Moped-Modell, verrostet, halb im Gras
func _hinlegen(q: Dictionary) -> Node3D:
	if DisplayServer.get_name() == "headless": return null
	var n := Node3D.new(); add_child(n); var o := Vector2(q.ort[0], q.ort[1]); n.global_position = Vector3(o.x, Strecke.hoehe(o), o.y); n.rotation.y = float(q.dreh); var d: Array = DINGE[int(q.id)]
	var t := modell(str(d[2])); t.position.y += .045; n.add_child(t)
	var hx := Strecke.hoehe(o + Vector2(.5, 0)) - Strecke.hoehe(o - Vector2(.5, 0)); var hz := Strecke.hoehe(o + Vector2(0, .5)) - Strecke.hoehe(o - Vector2(0, .5)); n.global_basis = Basis(Vector3(0, 0, 1), atan(hx)) * Basis(Vector3(1, 0, 0), -atan(hz)) * n.global_basis
	return n

## Modellteil flach auf den Boden gelegt, Mitte im Ursprung
static func modell(knoten: String) -> Node3D:
	var aus := Node3D.new()
	if _teile.is_empty():
		var s: PackedScene = load("res://assets/models/mopeds/s51.glb"); if s: _teile.szene = s.instantiate()
	var w: Node = _teile.get("szene"); var q: Node3D = w.find_child(knoten, true, false) if w else null; if q == null and w: q = w.find_child("auspuff__stock", true, false)
	if q == null: return aus
	var k: Node3D = q.duplicate(0); k.transform = Transform3D(); k.visible = true; var ko: Node3D = w.find_child(knoten + "__k", true, false)   # Zylinder: der Kopf ist ein eigenes Stück
	if ko: ko = ko.duplicate(0); ko.visible = true; k.add_child(ko)
	var F: GDScript = load("res://scripts/jobs/fracht.gd"); var box := AABB(); var erst := true; var ms := k.find_children("*", "MeshInstance3D", true, false); if k is MeshInstance3D: ms.append(k)
	for m: MeshInstance3D in ms:
		var x := Transform3D(); var u: Node = m; while u != k: x = (u as Node3D).transform * x; u = u.get_parent()
		var b := x * m.mesh.get_aabb(); box = b if erst else box.merge(b); erst = false; m.visible = true; m.visibility_range_end = 130.0
		for i in m.mesh.get_surface_count():
			var a: Material = m.mesh.surface_get_material(i); var mn := str(a.resource_name) if a else ""; m.set_surface_override_material(i, _rostig(knoten.get_slice("__", 0) + "/" + mn, F))
	aus.add_child(k); var g := box.size; var dreh := Basis()                     # duennste Achse nach oben
	if g.x <= g.y and g.x <= g.z: dreh = Basis(Vector3.BACK, PI * .5)
	elif g.z <= g.y and g.z <= g.x: dreh = Basis(Vector3.RIGHT, PI * .5)
	k.transform = Transform3D(dreh, Vector3.ZERO); var bb := k.transform * box; k.position = -bb.get_center() + Vector3(0, bb.size.y * .5 - .025, 0); return aus
static func _rostig(n: String, F: GDScript) -> Material:
	if n in _teile: return _teile[n]
	var m: ShaderMaterial = F.material(.75).duplicate(); var weich := n.begins_with("reifen") or n.begins_with("sitzbank"); var glas := n.contains("glas") or n.contains("licht"); var lack := n.contains("lack") or n.begins_with("kotfluegel"); var alu := n.begins_with("zylinder") or n.begins_with("vergaser") or n.begins_with("felgen")
	m.set_shader_parameter("rost", .06 if weich or glas else (.45 if alu else .72)); m.set_shader_parameter("fest", .20 if weich else (.95 if glas else (.50 if lack else .72 if alu else .90)))
	m.set_shader_parameter("grund", Color(.115, .11, .105) if weich else (Color(.34, .36, .35) if glas else (Color(.36, .13, .09) if lack else (Color(.56, .555, .53) if alu else Color(.40, .385, .365))))); _teile[n] = m; return m
