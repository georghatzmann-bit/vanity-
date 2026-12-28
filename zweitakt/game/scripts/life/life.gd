extends Node3D
## LEBEN: Verkehr, parkende Autos, Bus, Fussgaenger, Tiere, Blitzer und (falls vorhanden) die Streife.
## Fuer andere Module:
##   naechste_spur(ort: Vector2, richtung := Vector2.ZERO) -> {id, s, d, pos, dir, tempo (m/s), name} oder {}
##   route(von: Vector2, nach: Vector2, richtung := Vector2.ZERO) -> PackedInt32Array   Spuren und Verbindungen in Fahrreihenfolge
##   linie(teile) -> PackedVector3Array   fahrbare Linie dazu (alle 2 m, mit Hoehe)
##   fahre(art, teile, opt := {}) -> Wagen   Auto auf fester Strecke fahren lassen (opt: tempo m/s, farbe, kz, ab, kreis); weg(wagen) entfernt es
##   dichte(0..1), autos() -> Array, police (Knoten oder null), netz, verkehr, parkend, passanten, tiere, radar
## Kinder: jedes Teil ist eine eigene Datei in scripts/life/ und fehlt ohne Absturz.
const Faeden := preload("res://scripts/core/faeden.gd")
const Netz := preload("res://scripts/life/netz.gd")
const Verkehr := preload("res://scripts/life/verkehr.gd")
const Startklar := preload("res://scripts/core/startklar.gd")
var netz := Netz.new()
var verkehr: Verkehr = null
var parkend: Node = null
var passanten: Node = null
var tiere: Node = null
var radar: Node = null
var police: Node = null
var nur: Array = []                            ## Test: nur diese Teile bauen (leer = alle)
var bilder := DisplayServer.get_name() != "headless" or OS.get_cmdline_user_args().has("--wie-bild")          # --wie-bild: Zeitlinie ohne Fenster messen, aber mit allem, was sonst nur mit Bild geladen wird
const ZL := preload("res://scripts/core/zeitlinie.gd")
var _welt: Node = null; var _halt: Array = []

func build(world: Node) -> void:
	_welt = world
	ZL.notiz("Strassennetz"); if not netz.laden(): push_warning("Leben: game/baked/leben fehlt (tools/bake_life.py)"); return
	var sys: Dictionary = world.sys if world and world.get("sys") is Dictionary else {}; netz.boden = sys.get("ground")
	ZL.notiz("Verkehr"); verkehr = Verkehr.new(); verkehr.name = "Verkehr"; verkehr.boden = netz.boden; verkehr.props = sys.get("props"); if verkehr.props: Verkehr.VNetz.Kram.setup(verkehr.props)          # Rohre und Zaeune am Rand: Bus und Sattelzug meiden Ecken, an denen sie sie streifen
	verkehr.bilder = bilder; verkehr.vorrat_spaeter = true
	if bilder:                                                                 # Vorfahrt, Kreisel und Buslinie ausrechnen: reine Rechnerei, im Hintergrund, solange fasst das Netz niemand an
		var r := WorkerThreadPool.add_task(verkehr.nz.richten.bind(netz), true, "Verkehrsnetz")
		while not WorkerThreadPool.is_task_completed(r): await get_tree().process_frame
		Faeden.warte(r); verkehr.gerichtet = true
	add_child(verkehr); verkehr.setup(netz); add_to_group("spart"); _stufe = str(Game.settings.get("preset", "hoch")); verkehr.grafik(_stufe)
	if bilder:                                                                 # Modelle im Hintergrund einlesen, dann Art fuer Art aufstellen
		_halt = await ZL.hole(self, Verkehr.VORRAT.keys().map(func(a: String) -> String: return Verkehr.Kat.ORT + a + ".glb") + ["polizei/streife", "polizei/teile", "mopeds/beta", "mopeds/teile"].map(func(a: String) -> String: return "res://assets/models/" + a + ".glb"))
		for a: String in Verkehr.VORRAT: verkehr.vorrat(a); await ZL.atmen(self)
	Events.time_changed.connect(_zeit); Events.weather_changed.connect(_wetter); Events.graphics_changed.connect(_grafik)
	for t: Array in [["parkend", "parkend.gd"], ["passanten", "passanten.gd"], ["tiere", "tiere.gd"], ["radar", "radar.gd"]]:
		var pf: String = "res://scripts/life/" + str(t[1])
		if not nur.is_empty() and not t[0] in nur or not ResourceLoader.exists(pf): continue
		ZL.notiz("Leben " + str(t[0])); var n: Node = load(pf).new(); n.name = str(t[0]).capitalize(); set(t[0], n); add_child(n); await n.setup(self)
		if is_inside_tree(): await get_tree().process_frame
	ZL.notiz("Leben raeumen und Polizei"); if parkend: await _strasse_raeumen()
	await ZL.atmen(self); ZL.notiz("Polizei")
	if ResourceLoader.exists("res://scripts/life/police.gd") and (nur.is_empty() or "police" in nur):
		var s: Script = load("res://scripts/life/police.gd")
		if s and s.can_instantiate(): police = s.new(); add_child(police); await police.build(world); verkehr.streife = police; await ZL.atmen(self)
	verkehr.dichte = float(Game.regel("traffic")) * Startklar.verkehr; _zeit(verkehr.stunde)

## Parkende Autos, die in eine befahrene Spur ragen, kommen weg (die Stellen stammen aus dem Luftbild, manche liegen auf der Fahrbahn)
var geraeumt := 0
func _strasse_raeumen() -> void:
	for i in parkend.n:
		if i % 8 == 0: await ZL.atmen(self)
		var o: Vector3 = parkend.ort[i]; var p := Vector2(o.x, o.z); var f: Dictionary = parkend.Kat.info(parkend.ARTEN[parkend.typ[i]])
		if f.is_empty(): continue
		var h := Vector2(-sin(parkend.gier[i]), -cos(parkend.gier[i])); var re := Vector2(-h.y, h.x); var bu := float(f.bug); var he := float(f.heck); var br := float(f.B) * .5; var u := netz.umkreis(p, 14.0); var teile := {}; var weg_ := false
		for k in range(0, u.size(), 2):
			if not netz.gut[u[k]] or netz.flach(u[k], u[k + 1]).distance_squared_to(p) > 420.0: continue
			(teile.get_or_add(u[k], []) as Array).append(u[k + 1])
			for c in netz.nx[u[k]]: if netz.gut[c] and not teile.has(c): teile[c] = range(4, netz._n[c] + 4, 8)      # auch die Bahnen ueber die Kreuzung
		for t: int in teile:
			var luft := 1.44 if t < netz.spuren else 4.4                                             # an der Kreuzung mehr: dort wird abgebogen (und Parken ist da verboten)
			for z: int in teile[t]:
				for m in range(maxi(0, z - 4), mini(netz._n[t], z + 5)):
					var q := netz.flach(t, m) - p; var a := q.dot(h); var b := q.dot(re); var dx := maxf(maxf(-he - a, a - bu), 0.0); var dy := maxf(absf(b) - br, 0.0)
					if dx * dx + dy * dy < luft: weg_ = true; break
				if weg_: break
			if weg_: break
		if weg_: parkend.ort[i] = Vector3(9000, 0, 9000); parkend.da[i] = 0; geraeumt += 1

var _regel_t := 0.0
func _process(d: float) -> void:
	_regel_t -= d
	if _regel_t <= 0.0 and verkehr: _regel_t = .25; verkehr.dichte = float(Game.regel("traffic")) * Startklar.verkehr          # Einstellung mal Wert der Grafikstufe
func stream(cam: Vector3) -> void:
	for n in [parkend, passanten, tiere]: if n and n.has_method("stream"): n.stream(cam)

func _zeit(h: float) -> void:
	if verkehr == null: return
	verkehr.stunde = h; var nacht := h < 6.4 or h > 20.2 or verkehr.naesse > .4 or verkehr.has_meta("dunst")
	verkehr.nacht = nacht
	for n in [parkend, passanten, tiere, radar]: if n and n.has_method("zeit"): n.zeit(h, h < 6.4 or h > 20.2)
func _wetter(k: String) -> void:
	if verkehr == null: return
	verkehr.naesse = {regen = 1.0, gewitter = 1.0, nebel = .3}.get(k, 0.0)
	if k == "nebel": verkehr.set_meta("dunst", true)
	elif verkehr.has_meta("dunst"): verkehr.remove_meta("dunst")
	for n in [parkend, passanten, tiere]: if n and n.has_method("wetter"): n.wetter(k)
	_zeit(verkehr.stunde)
var _stufe := ""
## Sparschritt der Automatik auf "niedrig" (sky.gd karg())
func sparen() -> void: if _stufe == "niedrig": verkehr.grafik(_stufe)
func _grafik(p: String) -> void:
	_stufe = p; if verkehr: verkehr.grafik(p)
	for n in [parkend, passanten, tiere]: if n and n.has_method("grafik"): n.grafik(p)

# ================================================================ API
func naechste_spur(ort: Vector2, richtung := Vector2.ZERO, weit := 14.0) -> Dictionary: return netz.naechste_spur(ort, richtung, weit) if netz.ok else {}
func route(von: Vector2, nach: Vector2, richtung := Vector2.ZERO) -> PackedInt32Array: return netz.route(von, nach, richtung) if netz.ok else PackedInt32Array()
func linie(teile: PackedInt32Array, ab := 0.0) -> PackedVector3Array: return netz.linie(teile, ab)
func fahre(art: String, teile: PackedInt32Array, opt := {}) -> Verkehr.Wagen: return verkehr.fahre(art, teile, opt) if verkehr else null
func weg(w: Verkehr.Wagen) -> void: if verkehr and w in verkehr.wagen: verkehr.weg(w)
func autos() -> Array: return verkehr.wagen if verkehr else []
func dichte(x: float) -> void: Game.setze_regel("traffic", clampf(x, 0.0, 1.0))
## Unfallgegner melden: Zusammenstoss des Mopeds mit einem Auto (parkend oder fahrend)
func rempler(staerke: float, ort: Vector3) -> void:
	if police and police.has_method("melden") and staerke > 2.0: police.melden("rempler", "Auto angefahren", 2 if staerke < 6.0 else 3)
	if staerke > 3.0 and Time.get_ticks_msec() - int(get_meta("spruch", -20000)) > 9000:
		set_meta("spruch", Time.get_ticks_msec()); Events.say.emit("Autofahrer", ["He! Pass doch auf!", "Mein schöner Lack!", "Hast du Tomaten auf den Augen?", "Bremsen ist das andere Pedal!", "Ja spinnst du denn?"].pick_random(), 3.0)
