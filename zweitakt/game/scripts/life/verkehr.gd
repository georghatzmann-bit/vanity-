extends Node3D
## FAHRENDER VERKEHR. Hoechstens 60 Wagen rund um die Kamera, dazu die Buslinie. Jeder Wagen faehrt auf dem Spurnetz (netz.gd) und
## haelt Abstand (IDM), beachtet Vorfahrt, rechts vor links, Ampeln und Kreisel, bremst, hupt und weicht aus, wenn das Moped im Weg ist.
##   wagen: Array[Wagen] · setze(art, spur, s, opt) -> Wagen · fahre(art, teile, opt) -> Wagen · weg(w) · getroffen(w, staerke, richtung)
## Darstellung: nah (< 34 m) echte Knoten mit Raedern, dahinter gesammelt (MultiMesh). Koerper zum Anstossen nur in der Naehe des Mopeds (Ebene 4).
const Kat := preload("res://scripts/life/auto_katalog.gd")
const Fz := preload("res://scripts/life/fahrzeug.gd")
const Netz := preload("res://scripts/life/netz.gd")
const VNetz := preload("res://scripts/life/verkehr_netz.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const HOECHSTENS := 60
const R_NAH := 34.0
const R_MITTE := 125.0
const R_WEG := 460.0
const R_WEG_A8 := 950.0
const R_KOERPER := 46.0
const G := 9.81
enum {ROT, ROTGELB, GRUEN, GELB}                 ## wie props.gd

class Wagen extends RefCounted:
	var nr := 0; var art := ""; var info := {}; var farbe := 0; var kz := 0; var zufall := 0.0
	var bug := 2.0; var heck := 2.0; var hinten := 2.0; var breit := 1.8; var rs := 1.3        ## hinten = Heck samt Anhaenger, rs = halber Radstand
	var pfad := PackedInt32Array(); var pi := 0; var s := 0.0                                 ## s = Wagenmitte auf dem aktuellen Teil
	var v := 0.0; var a := 0.0; var wunsch := 0.0; var vmax := 50.0; var stil := 1.0; var zug := 1.6
	var vers := 0.0; var vers_z := 0.0; var vers_v := 0.0                                     ## seitlicher Versatz (+ = rechts)
	var bits := 256; var denk := 0.0; var warte := 0.0; var block := 0.0; var frei := -1; var frei2 := -1
	var schock := 0.0; var halt_t := 0.0; var hupe_t := 0.0; var alarm := 0.0
	var p := Vector3.ZERO; var h := Vector2(0, -1); var xf := Transform3D(); var ab := 999.0    ## ab = Abstand zur Kamera
	var nick := 0.0; var nick_v := 0.0; var roll := 0.0; var roll_v := 0.0; var lenk := 0.0; var a_ist := 0.0; var gier := 0.0
	var nah: Node3D = null; var koerper: AnimatableBody3D = null
	var fest := false; var kreis := false; var halte: Array = []; var halt_i := -1             ## feste Strecke / Rundkurs / Haltestellen
	var melde := PackedInt32Array()
	var anh: Anhang = null
	var ueber := false; var nass := 1.0; var bild := 0
	var grund := -1; var grund_art := 0                                                       ## auf wen er wartet (nr; -1 niemand, -2 Moped/Streife/Fussgaenger) und warum: 1 Vordermann, 2 Vorfahrt, 3 kein Platz dahinter, 4 Engstelle
	var vorgel := 0.0; var laesst := -1; var runde := 0; var weich := 0.0; var bitte_t := -99.0; var bitte_zu := 0.0; var nerv := 0.0; var stand := 0.0                    ## Vortritt bekommen (s) · wen er gerade vorlaesst · wie lange das Moped ihn schon aufhaelt · wie lange er steht
	func teil() -> int: return pfad[pi]
class Anhang extends RefCounted:
	var art := ""; var info := {}; var vorn := 1.6; var achse := 8.7; var q := Vector2.ZERO; var h := Vector2(0, -1); var xf := Transform3D(); var nah: Node3D = null; var koerper: AnimatableBody3D = null; var breit := 2.5

var netz: Netz
var nz := VNetz.new()
var wagen: Array[Wagen] = []
var auf: Array = []                            ## Teil -> Array[Wagen] (wer faehrt gerade darauf)
var kommt: Array = []                          ## Verbindung -> Array[Wagen] (wer will demnaechst darueber)
var dichte := 0.7; var stunde := 15.0; var nacht := false; var naesse := 0.0
var props: Node = null; var boden: Node = null
var hindernisse: Array = []                    ## [Vector2 Ort, Vector2 Tempo, Radius, Hoehe, Art] - Mopeds, Streife, Fussgaenger auf der Fahrbahn
var fuss: Array = []                           ## fuellt passanten.gd
var streife: Node = null
var kamera := Vector3.ZERO; var blick := Vector3.FORWARD
var spieler := {}                              ## {p, v, y, spur, s}
var statistik := {haenger = 0, sichtbar = 0, knoten = 0, vortritt = 0, umgeplant = 0, ueberholt = 0, gesetzt = 0, entfernt = 0, hupen = 0, treffer = 0}
var bilder := true
signal treffer(w: Wagen, staerke: float)
var _nr := 0; var _mm := {}; var _pool := {}; var _kpool := {}; var _rng := RandomNumberGenerator.new(); var _gibt := PackedByteArray(); var _zip: Array = []; var _amp_s := PackedFloat32Array(); var _amp_i := PackedInt32Array()
var _a8: PackedInt32Array = []; var _a8_mitte := PackedVector2Array(); var _t := 0.0; var _nach_t := 0.0; var _sp_t := 0.0; var _erst := true; var _kam := Vector3.ZERO; var _ton: Array = []; var _ton_t := 0.0; var _bild := 0; var _licht_t := 0.0
var _busse: Array[Wagen] = []; var _gaeste: Array = []; var _bitte := {}; var _loes_t := 0.0; var _gassen := {}; var _lange: Array[Wagen] = []

func setup(n: Netz) -> void:
	netz = n; nz.richten(n); physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _rng.randomize()
	var z := netz.teile.size(); auf.resize(z); kommt.resize(z); _gibt.resize(z); _zip.resize(z); _amp_s.resize(z); _amp_i.resize(z)
	for i in z:
		auf[i] = []; kommt[i] = []; _amp_i[i] = -1
		if i < netz.spuren:
			var t: Dictionary = netz.teile[i]
			if t.amp != null: _amp_i[i] = int(t.amp[0]); _amp_s[i] = float(t.amp[1])
			if str(t.k) == "motorway" and netz.gut[i]: _a8.append(i); _a8_mitte.append(netz.flach(i, int(t.n) / 2))
		else:
			var zi := PackedInt32Array(); var bahn := str(netz.teile[netz.nach[i]].k) == "motorway"
			for f: PackedFloat32Array in netz.kf[i]:
				if bahn and netz.nach[int(f[0])] == netz.nach[i]: zi.append(int(f[0])); zi.append(int(f[1])); zi.append(int(f[3]))             # Autobahn: Reissverschluss statt anhalten
				elif f[5] == 1.0: _gibt[i] = 1
			_zip[i] = zi
	if not bilder: return
	for art: String in ["klein", "kompakt", "kombi", "suv", "limo", "transporter", "oldie", "zugmaschine", "auflieger", "bus", "traktor", "anhaenger"]:
		var m := Kat.viele(art)
		if m.is_empty(): continue
		var e := {}
		for k: String in ["k1", "k2"]:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = m.get(k); mm.instance_count = HOECHSTENS + 4; mm.visible_instance_count = 0; mm.custom_aabb = AABB(Vector3(-2500, -200, -2500), Vector3(5000, 900, 5000))
			var q := MultiMeshInstance3D.new(); q.multimesh = mm; q.name = art + "_" + k; q.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k == "k1" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; add_child(q); e[k] = mm
		_mm[art] = [e.k1, e.k2, 0, 0]

# ================================================================ Wagen anlegen und entfernen
func setze(art: String, teil: int, s: float, opt := {}) -> Wagen:
	var i := Kat.info(art)
	if i.is_empty(): return null
	var w := Wagen.new(); w.nr = _nr; _nr += 1; w.art = art; w.info = i; w.farbe = int(opt.get("farbe", Kat.farbe(art, _rng.randi() & 0xffff))); w.kz = int(opt.get("kz", _rng.randi_range(0, 89))); w.zufall = float(opt.get("zufall", _rng.randf()))
	w.bug = i.bug; w.heck = i.heck; w.hinten = i.heck; w.breit = i.B; var ax: Array = i.achsen; w.rs = (float(ax[-1]) - float(ax[0])) * .5
	w.stil = float(opt.get("stil", _rng.randf_range(.90, 1.06))); w.zug = 1.7; w.vmax = 60.0
	match art:
		"zugmaschine": w.vmax = 24.4; w.zug = .75; w.stil = minf(w.stil, .98)
		"traktor": w.vmax = 11.4; w.zug = .8
		"bus": w.vmax = 23.0; w.zug = 1.0; w.stil = .92
		"transporter": w.vmax = 36.0; w.zug = 1.3
		"oldie": w.vmax = 25.0; w.zug = 1.0; w.stil = .88
	if opt.has("tempo"): w.vmax = float(opt.tempo)
	w.pfad = PackedInt32Array(opt.get("teile", [teil])); w.fest = opt.has("teile"); w.kreis = opt.get("kreis", false); w.s = s
	if art in ["zugmaschine", "traktor"] and not opt.get("solo", false):
		var x := Anhang.new(); x.art = "auflieger" if art == "zugmaschine" else "anhaenger"; x.info = Kat.info(x.art)
		if not x.info.is_empty():
			var ac: Array = x.info.achsen; x.vorn = float(i.get("sattel", i.get("haken", 2.0))); x.achse = (float(ac[0]) + float(ac[-1])) * .5; x.breit = x.info.B; w.anh = x; w.hinten = x.vorn + float(x.info.heck)
	auf[w.teil()].append(w); wagen.append(w); _verlaengern(w); _melden(w); w.v = float(opt.get("v", minf(netz.tempo(w.teil(), s) * w.stil, w.vmax))); w.denk = _rng.randf() * .1; w.bits = 256; statistik.gesetzt += 1
	_stellen(w, 0.0, true); return w

## Wagen auf fester Strecke fahren lassen (Missionen, Begleitfahrzeuge). opt: tempo m/s, farbe, kz, ab (Meter), kreis
func fahre(art: String, teile: PackedInt32Array, opt := {}) -> Wagen:
	if teile.is_empty(): return null
	var o: Dictionary = opt.duplicate(); o.teile = teile; return setze(art, teile[0], float(opt.get("ab", 0.0)), o)

func weg(w: Wagen) -> void:
	auf[w.teil()].erase(w); _abmelden(w); wagen.erase(w); _busse.erase(w); _nah_weg(w); _koerper_weg(w); statistik.entfernt += 1

func _melden(w: Wagen) -> void:
	_abmelden(w)
	for i in range(w.pi + 1, mini(w.pfad.size(), w.pi + 7)): if w.pfad[i] >= netz.spuren: kommt[w.pfad[i]].append(w); w.melde.append(w.pfad[i])
func _abmelden(w: Wagen) -> void:
	for c in w.melde: kommt[c].erase(w)
	w.melde.clear()

## Naechste Strassen auswuerfeln: eher geradeaus und auf groesseren Strassen, Lkw meiden enge Ecken
func _verlaengern(w: Wagen) -> void:
	if w.pi > 6:
		var ab := w.pi - 4; w.pfad = w.pfad.slice(ab); w.pi -= ab
	if w.fest:
		if w.kreis and w.pfad.size() - w.pi < 14 and w.has_meta("runde"): w.pfad.append_array(w.get_meta("runde"))
		return
	var sp := netz.spuren
	while w.pfad.size() - w.pi < 13:
		var t := w.pfad[-1]
		if t >= sp: w.pfad.append(netz.nach[t]); continue
		var best := -1; var bw := 0.0; var gross := w.art in ["zugmaschine", "traktor", "bus"]; var vonk := str(netz.teile[t].k)
		for c in netz.nx[t]:
			var z := netz.nach[c]
			if not netz.gut[z]: continue
			var k := str(netz.teile[z].k); var g: float = {motorway = 1.0, motorway_link = .22, secondary = 1.0, tertiary = .7, residential = .34, living_street = .05, service = .12}.get(k, .1); var x := absf(netz.winkel[c])
			if vonk == "motorway" and k == "motorway_link": g = .6
			if vonk == "motorway" and k == "motorway" and int(netz.teile[z].ns) > int(netz.teile[t].ns) and int(netz.teile[z].li) == 0: g *= .07      # Ausfaedelspur nur, wer abfahren will
			if vonk != "motorway" and k == "motorway_link": g = .5
			if w.art == "traktor" and k.begins_with("motorway"): g = .0001
			g *= 1.0 if x < 35.0 else (.55 if x < 120.0 else .04)
			if gross and x > 60.0: g *= .03 if k == "residential" or vonk == "residential" else .12
			if netz.teile[z].schmal: g *= .12
			if gross and nz.eng_kurvig(z): g *= .02
			if gross and w.art != "traktor" and x > 25.0 and not nz.bus_passt(netz, c): g *= .01         # hier kaeme er nicht um die Hausecke
			if gross and float(netz.teile[z].w) < 6.4 and not k.begins_with("motorway"): g *= .02      # Lkw bleiben auf breiten Strassen
			if netz.teile[t].j and netz.teile[z].j: g *= 1.1 if w.runde < 5 else .02                       # nicht ewig im Kreis fahren
			g *= .25 + _rng.randf()
			if g > bw: bw = g; best = c
		if best < 0: break
		w.pfad.append(best); w.runde = w.runde + 1 if netz.teile[netz.nach[best]].j else 0

# ================================================================ Hauptschleife
func _process(dt: float) -> void:
	if netz == null or not netz.ok: return
	dt = minf(dt, .1)
	var cam := get_viewport().get_camera_3d() if bilder else null
	if cam: kamera = cam.global_position; blick = -cam.global_basis.z
	schritt(dt)
	if bilder: _zeichnen(dt); _toene(dt)

## Ein Rechenschritt (auch fuer Tests ohne Bild)
func schritt(dt: float) -> void:
	_t += dt; _spieler_lesen(dt); _bild += 1
	var i := wagen.size() - 1
	while i >= 0:
		var w := wagen[i]; i -= 1; w.denk -= dt
		if w.denk <= 0.0:
			var takt := .10 if w.ab < 90.0 else (.18 if w.ab < 250.0 else .26)
			_denken(w, takt); w.denk += takt
		w.a_ist += (w.a - w.a_ist) * minf(1.0, dt * 7.0); w.v = maxf(0.0, w.v + w.a_ist * dt)
		if w.v < .04 and w.a <= 0.0: w.v = 0.0
		w.s += w.v * dt; var l := netz.l[w.teil()]; var ende := false
		while w.s >= l:
			if w.pi + 1 >= w.pfad.size(): ende = true; break
			w.s -= l; auf[w.teil()].erase(w); w.pi += 1; auf[w.teil()].append(w); l = netz.l[w.teil()]
			_verlaengern(w)
			_melden(w)
			if w.frei == w.teil() or w.frei2 == w.teil(): w.frei = w.frei2 if w.frei2 != w.teil() else -1; w.frei2 = -1
		if ende: weg(w); continue
		w.vers += clampf(w.vers_z - w.vers, -1.0, 1.0) * minf(1.0, dt * 2.6) * clampf(w.v * .28, .0, 1.0); w.schock = maxf(0.0, w.schock - dt); w.hupe_t = maxf(0.0, w.hupe_t - dt); w.alarm = maxf(0.0, w.alarm - dt); w.vorgel = maxf(0.0, w.vorgel - dt); w.stand = w.stand + dt if w.v < .3 and w.halt_t <= 0.0 else 0.0
		if w.ab < 160.0 or (w.nr + _bild) % 3 == 0: _stellen(w, dt if w.ab < 160.0 else dt * 3.0)
	_loes_t -= dt
	if _loes_t <= 0.0: _loes_t = 1.0; _verklemmt()
	_nach_t -= dt
	if kamera.distance_squared_to(_kam) > 40000.0: _erst = true                                    # Spieler versetzt: gleich neu fuellen
	_kam = kamera
	if _nach_t <= 0.0 or _erst: _nach_t = .12; _nachschub()

# ================================================================ Fahrer-Kopf
func _idm(w: Wagen, vz: float, luft: float, vl: float) -> float:
	var frei := 1.0 - pow(w.v / maxf(vz, .3), 4.0) if w.v <= vz else -minf(1.0, (w.v - vz) * .55) * 1.4
	if luft > 400.0: return w.zug * frei
	var s_ := 2.0 + maxf(0.0, w.v * 1.25 + w.v * (w.v - vl) / (2.0 * sqrt(w.zug * 2.2))); var g := maxf(luft, .15)
	return clampf(minf(w.zug * frei, w.zug * (frei if frei < 0.0 else 1.0) - w.zug * (s_ / g) * (s_ / g)), -8.5, w.zug)
func _halten(w: Wagen, d: float) -> float:
	if d < .25: return -4.0 if w.v > .05 else -1.0
	return minf(w.zug, _idm(w, 60.0, d + 1.35, 0.0)) if w.v * w.v / (2.0 * d) < 3.0 else -clampf(w.v * w.v / (2.0 * d) + .4, 0.0, 9.0)

func _denken(w: Wagen, dt: float) -> void:
	var sp := netz.spuren; var n := w.pfad.size(); var cur := w.teil(); var st := w.stil * (1.0 - .16 * naesse); var vz := minf(netz.tempo(cur, w.s) * st, w.vmax)
	var look := w.v * w.v * .28 + w.v * 1.4 + 14.0
	# --- Tempo voraus (Kurven, Limits)
	var d := netz.l[cur] - w.s; var i := w.pi + 1
	while i < n and d < look:
		var vn := netz.tempo(w.pfad[i], 0.0) * st; vz = minf(vz, sqrt(vn * vn + 3.2 * d)); d += netz.l[w.pfad[i]]; i += 1
	if i >= n and d < look and w.fest and not w.kreis: vz = minf(vz, sqrt(3.0 * maxf(0.0, d - w.bug)))
	# --- Vordermann (auch das Heck von Wagen, die an einer Gabelung in die andere Richtung abbiegen)
	var luft := 999.0; var vl := 0.0; var vorn := -1; d = -w.s; i = w.pi; w.grund = -1; w.grund_art = 0
	while i < n and d < look + 20.0:
		var t := w.pfad[i]
		for o: Wagen in auf[t]:
			if o == w or i == w.pi and (o.s < w.s or o.s == w.s and o.nr < w.nr): continue
			var g := d + o.s - o.hinten - w.bug
			if g < luft: luft = g; vl = o.v; vorn = o.nr
		if t >= sp:
			var gb := nz.gabel[t]
			for k in range(0, gb.size(), 2):
				var c := int(gb[k]); var frei_ab := gb[k + 1]
				if i == w.pi and w.s - w.hinten > frei_ab: continue
				for o: Wagen in auf[c]:
					if o == w or o.s - o.hinten > frei_ab or i == w.pi and (o.s < w.s or o.s == w.s and o.nr < w.nr): continue
					var g := d + o.s - o.hinten - w.bug
					if g < luft: luft = g; vl = o.v; vorn = o.nr
				for o: Wagen in auf[netz.nach[c]]:
					if o == w or o.pi < 1 or o.pfad[o.pi - 1] != c or netz.l[c] + o.s - o.hinten > frei_ab: continue
					var g := d + netz.l[c] + o.s - o.hinten - w.bug
					if g < luft: luft = g; vl = o.v; vorn = o.nr
		if luft < 900.0: break
		d += netz.l[t]; i += 1
	# Zusammenlauf auf dieselbe Spur: wer naeher am Ziel ist, faehrt voraus
	i = w.pi if cur >= sp else w.pi + 1
	if i < n and (cur >= sp or w.frei == w.pfad[i]):
		var c := w.pfad[i]; var bis_ := netz.l[c] - w.s if cur >= sp else netz.l[cur] - w.s + netz.l[c]
		for f: PackedFloat32Array in netz.kf[c]:
			var o2 := int(f[0])
			if netz.nach[o2] != netz.nach[c] or _im_zip(c, o2): continue
			for o: Wagen in auf[o2]:
				var dx := netz.l[o2] - o.s
				if dx > bis_ or dx == bis_ and o.nr < w.nr: continue
				var g := bis_ - dx - o.hinten - w.bug
				if g < luft: luft = maxf(g, .3); vl = o.v; vorn = o.nr
	var acc := _idm(w, vz, luft, vl)
	if luft < 7.0 and vl < .6: w.grund = vorn; w.grund_art = 1
	# --- Engstelle: nur einer passt durch, wer zuerst da ist
	d = -w.s; i = w.pi
	while i < n and d < look:
		for z: PackedFloat32Array in nz.zone[w.pfad[i]]:
			if z[5] > 0.0 and _lange.is_empty(): continue
			var da := d + z[0] - w.bug - 1.5
			if da < -1.0 or da > look: continue
			var tw := da / maxf(w.v, 1.5)
			for o: Wagen in auf[int(z[2])]:
				if o.s - o.hinten > z[4] or z[5] > 0.0 and w.bug + w.hinten < 9.0 and o.bug + o.hinten < 9.0: continue      # enge Kurve: nur Bus und Sattelzug brauchen beide Spuren
				var hin := z[3] - o.s - o.bug - 1.5; var to := hin / maxf(o.v, 1.5)
				if hin > -1.0 and (to > tw + .4 or to > tw - .4 and w.nr < o.nr or w.vorgel > 0.0 and o.v < .3): continue
				acc = minf(acc, _halten(w, maxf(0.0, da)))
				if w.v < .6 and da < 3.0: w.grund = o.nr; w.grund_art = 4
		d += netz.l[w.pfad[i]]; i += 1
	# --- Einfaedeln: wer naeher an der Engstelle ist, faehrt zuerst; der andere laesst eine Luecke
	d = netz.l[cur] - w.s; i = w.pi
	while i < n and d < 190.0:
		var c := w.pfad[i]
		if c >= sp and not (_zip[c] as PackedInt32Array).is_empty():
			var zz: PackedInt32Array = _zip[c]
			for j in range(0, zz.size(), 3):
				var o2 := zz[j]; var mein := d - netz.l[c] + zz[j + 1]
				for x: Wagen in auf[o2] + kommt[o2]:
					if x == w: continue
					var dx := netz.l[o2] - x.s if x.teil() == o2 else _bis(x, o2) + netz.l[o2]; var sein := dx - netz.l[o2] + zz[j + 2]
					var tw := mein / maxf(w.v, 4.0); var tx := sein / maxf(x.v, 4.0)
					if tx > tw + .15 or absf(tx - tw) <= .15 and (dx > d or dx == d and x.nr < w.nr): continue
					var g := d - dx - x.hinten - w.bug
					if dx < -x.hinten: continue
					acc = minf(acc, _idm(w, vz, g, x.v)) if g > 3.0 else minf(acc, _halten(w, maxf(.3, mein - w.bug - 2.0)) if mein > w.bug + 3.0 else clampf((x.v - w.v) * .5 - 2.5, -6.0, -1.5))
			break
		i += 1
		if i < n: d += netz.l[w.pfad[i]]
	# --- Kreuzungen und Ampeln
	if (w.frei != -1 or w.frei2 != -1) and cur < sp and w.v < .1 and w.stand > 2.0: w.frei = -1; w.frei2 = -1      # zugesagt, aber steckt fest: die Zusage zuruecknehmen, sonst warten alle aufeinander
	d = netz.l[cur] - w.s - w.bug; i = w.pi; var steht_vor := false
	while i < n - 1 and d < look + 4.0:
		var t := w.pfad[i]
		if t < sp:
			if _amp_i[t] >= 0 and props:
				var da := d - netz.l[t] + _amp_s[t]
				if da > -1.5 and da < look:
					var z := int(props.signal_state(_amp_i[t]))
					if z == ROT or z == ROTGELB or (z == GELB and da > w.v * w.v / 7.0): acc = minf(acc, _halten(w, da - .3)); steht_vor = da < 3.0
			var c := w.pfad[i + 1]
			if _gibt[c] and (w.frei != c and w.frei2 != c): acc = minf(acc, _idm(w, sqrt(16.0 + 3.4 * maxf(0.0, d)), 999.0, 0.0))
			if (w.frei != c and w.frei2 != c) and not (netz.kf[c] as Array).is_empty() and d > -1.5:
				var dh := d - netz.zurueck[c]; var bi: Array = _bitte.get(c, [])
				if not bi.is_empty() and i == w.pi and bi[1] > _t and int(bi[0]) != w.nr and (w.laesst == int(bi[0]) or w.v < 15.0 and dh > w.v * w.v / 3.6 + .5) and dh > -.5: w.laesst = int(bi[0]); acc = minf(acc, _halten(w, dh - .4)); break      # jemand wartet schon ewig: vorlassen
				if _darf(w, c, d):
					if dh < maxf(2.0, w.v * w.v / 5.0):
						if i == w.pi or w.frei == -1:
							w.frei = c
							if i + 3 < n and netz.l[w.pfad[i + 2]] < w.bug + w.hinten + 3.0 and not (netz.kf[w.pfad[i + 3]] as Array).is_empty(): w.frei2 = w.pfad[i + 3]      # kurzes Zwischenstueck: gleich beide zusagen, sonst stehen sich zwei mitten in der Kreuzung gegenueber
						else: w.frei2 = c
						w.laesst = -1
						if _t < w.bitte_t + 12.0: for k in _bitte.keys(): if int(_bitte[k][0]) == w.nr: _bitte.erase(k)
				else: acc = minf(acc, _halten(w, dh - .4)); steht_vor = steht_vor or dh < 3.5; break
		i += 1; d += netz.l[w.pfad[i]]
	# --- Blech an Blech: steht an der Kreuzung jemand quer in meiner Bahn? Grosse Fahrzeuge brauchen im Gegenverkehr Platz.
	w.weich = 0.0
	if w.ab < 330.0: acc = minf(acc, _quer(w, cur >= sp or netz.l[cur] - w.s - w.bug < 9.0 or w.s < 14.0 or nz.scharf(cur, w.s, w.bug + 10.0)))
	if w.bug + w.heck > 8.0 or w.anh:                                                         # lange Fahrzeuge holen beim Abbiegen aus
		var c := cur if cur >= sp else (w.pfad[w.pi + 1] if w.pi + 1 < n and netz.l[cur] - w.s < 12.0 else (w.pfad[w.pi - 1] if w.pi > 0 and w.s < 3.0 else -1))
		if c >= sp and netz.winkel[c] < 0.0 and (cur == c and w.s > netz.l[c] * .5 or cur == netz.nach[c]): c = -1      # nach dem Linksbogen nicht mehr nach rechts druecken: da schwenkt die Nase schon hin
		if c >= sp and absf(netz.winkel[c]) > 50.0 and w.weich == 0.0 and not nz.nachbar(netz, netz.von[c]) and not nz.nachbar(netz, netz.nach[c]): w.weich = -signf(netz.winkel[c]) * clampf(absf(netz.winkel[c]) / 85.0, .5, 1.1)
		if w.ab < 400.0: w.weich = _wand_klemme(w, w.weich)
	# --- Haltestelle
	if not w.halte.is_empty(): acc = minf(acc, _haltestelle(w, look, dt))
	# --- Kommt mir ein Ueberholer auf meiner Spur entgegen? Bremsen und Platz machen
	if cur < sp:
		var ge := nz.gegen(netz, cur)
		if ge >= 0: for o: Wagen in auf[ge]:
			if not o.ueber or o.vers > -.9: continue
			var ab := netz.l[cur] - w.s - o.s - w.bug - o.bug
			if ab > -4.0 and ab < 20.0 + (w.v + o.v) * 3.2: w.weich = maxf(w.weich, .7); acc = minf(acc, _halten(w, maxf(.5, (ab - 6.0) * w.v / maxf(w.v + o.v, 1.0))))
	# --- Mopeds, Streife, Fussgaenger
	if w.ab < 330.0 or not hindernisse.is_empty(): acc = minf(acc, _im_weg(w, dt, look))
	if w.schock > 0.0: acc = minf(acc, -6.5)
	w.a = acc; w.wunsch = vz
	if w.v < .4 and steht_vor: w.warte += dt
	elif w.v > 1.5: w.warte = 0.0
	if w.v < .2 and w.warte <= 0.0: w.block += dt
	elif w.v > 1.0: w.block = 0.0
	if w.grund_art == 3 and w.warte > 9.0 + float(w.nr % 5): _umplanen(w)
	# --- Lichter
	var b := 256
	if nacht: b |= Kat.LICHT
	if acc < -.9 and w.v > .3 or w.v < .3: b |= Kat.BREMSE
	if w.schock > 0.0 or w.alarm > 0.0: b |= Kat.BLINK_L | Kat.BLINK_R
	elif w.halt_t > 0.0: b |= Kat.BLINK_R
	else:
		var c := w.teil() if cur >= sp else (w.pfad[w.pi + 1] if w.pi + 1 < n and netz.l[cur] - w.s < 16.0 + w.v * 2.4 else -1)
		if c >= sp:
			var x := netz.winkel[c]; var raus: bool = netz.teile[netz.von[c]].j and not netz.teile[netz.nach[c]].j
			if raus or x > 38.0 and not netz.teile[netz.nach[c]].j: b |= Kat.BLINK_R
			elif x < -38.0: b |= Kat.BLINK_L
			elif netz.art(c) == "motorway" and int(netz.teile[netz.nach[c]].li) != int(netz.teile[netz.von[c]].li): b |= Kat.BLINK_L if int(netz.teile[netz.nach[c]].li) > int(netz.teile[netz.von[c]].li) else Kat.BLINK_R
		if w.ueber: b |= Kat.BLINK_L
	w.bits = b

## Tastet den eigenen Weg bis zum Bremspunkt ab und haelt vor fremdem Blech, das hineinragt
func _quer(w: Wagen, kreuzung: bool) -> float:
	var p2 := Vector2(w.p.x, w.p.z); var acc := 99.0; var re := Vector2(-w.h.y, w.h.x); var weit := w.v * w.v / 7.0 + 2.0; var bahn := PackedVector2Array(); var r := w.breit * .5 + (.35 if w.bug + w.heck > 8.0 else 0.0)
	for o in wagen:
		if o == w or absf(o.p.x - w.p.x) > 45.0 or absf(o.p.z - w.p.z) > 45.0 or absf(o.p.y - w.p.y) > 3.5: continue
		var q := Vector2(o.p.x, o.p.z) - p2; var vor := q.dot(w.h)
		if vor < -4.0: continue
		if o.breit + w.breit > 4.1 and o.h.dot(w.h) < (-.5 if w.breit < 2.2 else -.15) and absf(q.dot(re)) < (7.0 if w.breit < 2.2 else 12.0): w.weich = .55 if w.breit < 2.2 else .35
		if not kreuzung or o.grund == w.nr and o.v < .3 and (w.nr < o.nr and w.stand > 3.0 or w.vorgel > 0.0): continue
		if bahn.is_empty(): var u := w.bug + .3; while u < w.bug + weit + 1.0: var a := _auf(w, u); bahn.append(Vector2(a.x, a.z)); u += 1.0
		for teil in (2 if o.anh else 1):
			var m := p2 + q; var h := o.h; var bu := o.bug; var he := o.heck; var br := o.breit * .5
			if teil == 1: h = o.anh.h; m = m - o.h * o.anh.vorn; bu = float(o.anh.info.bug); he = float(o.anh.info.heck); br = o.anh.breit * .5
			if o.hinten > 6.0 and o.teil() >= netz.spuren: br += .3
			var rh := Vector2(-h.y, h.x)
			var kr := h.dot(w.h)
			for k in bahn.size():
				var e := bahn[k] - m
				if absf(e.dot(rh)) > br + r - .05: continue
				var x := e.dot(h); var tw := k / maxf(w.v, 1.5)
				if x < -he - .25: continue
				if x > bu + .25:                                                                    # noch nicht da: wer erreicht den Schnittpunkt zuerst?
					if o.v < 1.0 or kr < -.82 or o.teil() < netz.spuren or teil == 1: continue
					var to := (x - bu) / o.v
					if to > 2.6 or tw + (w.bug + w.hinten) / maxf(w.v, 2.5) + .3 < to or tw < to - .15 or tw < to + .15 and w.nr < o.nr: continue
				if o.v > 1.5 and kr < .6 and (x + he) / o.v + .35 < tw: break                       # bis ich da bin, ist er durch
				var b := _halten(w, maxf(0.0, k - .4)) if o.v < 1.0 or kr < .5 else _idm(w, 60.0, k + .2, o.v * kr); if b < acc: acc = b; if w.v < .5: w.grund = o.nr; w.grund_art = 2
				break
	return acc

## Seitlicher Versatz fuer lange Wagen: nur so weit, wie die Hauswaende es zulassen, und weg von der Wand, wenn sie zu nahe kommt (vorn, hinten und unter dem Wagen gemessen)
func _wand_klemme(w: Wagen, z: float) -> float:
	var re := Vector2(-w.h.y, w.h.x); var m := Vector2(w.p.x, w.p.z) - re * w.vers; var li := 9.0; var rl := 9.0
	for u: float in [-w.heck, -w.heck * .5, 0.0, w.bug * .5, w.bug]:
		var p := m + w.h * u
		if nz.haus_nah(p): rl = minf(rl, nz.wand_rechts(p, re)); li = minf(li, nz.wand_rechts(p, -re))
	if w.anh:                                                                                    # solange der Auflieger noch an der Wand entlang laeuft, bleibt auch die Zugmaschine drueben
		var ra := Vector2(-w.anh.h.y, w.anh.h.x)
		for u: float in [-2.5, 0.0, 3.0, 6.0]:
			var p := w.anh.q + w.anh.h * u
			if nz.haus_nah(p): rl = minf(rl, nz.wand_rechts(p, ra) + w.vers); li = minf(li, nz.wand_rechts(p, -ra) - w.vers)
	var i := w.pi; var d := -w.s                                                                 # und voraus auf dem Weg, damit er rechtzeitig hinueberzieht
	for u: float in [2.5, 5.0, 7.5, 10.0, 12.5, 15.0]:
		while i < w.pfad.size() - 1 and u - d > netz.l[w.pfad[i]]: d += netz.l[w.pfad[i]]; i += 1
		var t := w.pfad[i]; var p := netz.flach(t, int((u - d) * netz._st[t]))
		if nz.haus_nah(p): var ri := netz.richtung(t, u - d); var rq := Vector2(-ri.y, ri.x); rl = minf(rl, nz.wand_rechts(p, rq) + .1); li = minf(li, nz.wand_rechts(p, -rq) + .1)
	rl -= w.breit * .5 + .3; li -= w.breit * .5 + .3
	return (rl - li) * .5 if rl + li < 0.0 else clampf(z, -li, rl)

func _im_zip(c: int, o: int) -> bool:
	var z: PackedInt32Array = _zip[c]
	for j in range(0, z.size(), 3): if z[j] == o: return true
	return false

func _bis(x: Wagen, c: int) -> float:
	var d := netz.l[x.teil()] - x.s
	for i in range(x.pi + 1, x.pfad.size()):
		if x.pfad[i] == c: return d
		d += netz.l[x.pfad[i]]
	return 9999.0

## Darf w jetzt ueber die Verbindung c? d = Weg der Stossstange bis zum Kreuzungsrand
func _darf(w: Wagen, c: int, d: float, tief := 0) -> bool:
	var geduld := w.warte > 7.0 + float(w.nr % 5); var ziel := netz.nach[c]; var ring := nz.ring_von[c] >= 0; var lang := w.bug + w.hinten
	# Nur hinein, wenn der ganze Wagen dahinter auch wieder herauspasst. In den Kreisel nur, wenn die eigene Ausfahrt frei ist.
	if d < 16.0 and not ring:
		var k := w.pfad.find(c, w.pi)
		if nz.ring_ein[c] >= 0:
			if not _kreis_frei(w, k): return false
		elif not _raum(w, k, lang + 1.0): return false
	# Bus und Sattelzug brauchen beim Abbiegen die ganze Breite: nie zusammen mit jemandem, der aus der Gegenrichtung um dieselbe Ecke kommt
	if lang > 9.0:
		for ge in nz.gegenueber(netz, c, true):
			for x: Wagen in auf[ge]: if x != w and not (x.v < .3 and w.vorgel > 0.0): return _nein(w, x)
			for x: Wagen in kommt[ge]: if x != w and (x.frei == ge or x.frei2 == ge) and (x.v > .5 or w.nr > x.nr): return _nein(w, x)
			for x: Wagen in auf[netz.nach[ge]]: if x != w and x.s - x.hinten < 1.0 and (x.v > .3 or w.vorgel <= 0.0): return _nein(w, x)
		var gz := nz.gegen(netz, ziel) if absf(netz.winkel[c]) > 40.0 else -1                      # zwei Lange kommen direkt hinter der Ecke nicht aneinander vorbei
		if gz >= 0: for x: Wagen in auf[gz]: if x.bug + x.hinten > 9.0 and x.s + x.bug > netz.l[gz] - 28.0 - x.v * 4.0 and not (x.v < .3 and w.vorgel > 0.0): return _nein(w, x)
	if not _lange.is_empty():
		for ge in nz.gegenueber(netz, c, false):
			for l: Array in [auf[ge], kommt[ge], auf[netz.nach[ge]]]:
				for x: Wagen in l: if x != w and x.bug + x.hinten > 9.0 and not (x.v < .3 and w.vorgel > 0.0) and (l == auf[ge] or l == kommt[ge] and (x.frei == ge or x.frei2 == ge) or l == auf[netz.nach[ge]] and x.s < x.hinten + 1.0): return _nein(w, x)
	# Engstelle gleich hinter der Kreuzung: vorher warten, nicht mittendrin
	for z: PackedFloat32Array in nz.zone[ziel]:
		if z[0] < lang + 3.0:
			for o: Wagen in auf[int(z[2])]:
				if z[5] > 0.0 and lang < 9.0 and o.bug + o.hinten < 9.0: continue
				if o.s - o.hinten < z[4] and o.s + o.bug > z[3] - 2.0 - o.v * 2.5 and not (w.vorgel > 0.0 and o.v < .3): return _nein(w, o)
	# kurzes Stueck zwischen zwei Kreuzungen: nur losfahren, wenn auch die naechste frei ist
	if tief < 2 and not ring and nz.ring_ein[c] < 0 and netz.l[ziel] < lang + 3.0:
		var k := w.pfad.find(c, w.pi)
		if k >= 0 and k + 2 < w.pfad.size() and not (netz.kf[w.pfad[k + 2]] as Array).is_empty() and not _darf(w, w.pfad[k + 2], d + netz.l[c] + netz.l[ziel], tief + 1): return false
	var vm := maxf(minf(netz.tempo(c, netz.l[c] * .5) * w.stil, w.vmax), 2.5); var zieh := w.zug * .75
	for f: PackedFloat32Array in netz.kf[c]:
		var o := int(f[0])
		if f[5] >= 0.0 and _im_zip(c, o): continue
		var ich: float = maxf(d + f[2] + lang, .1); var t1 := maxf(0.0, vm - w.v) / zieh; var w1 := (w.v + vm) * .5 * t1; var tb := t1 + (ich - w1) / vm if w1 < ich else (-w.v + sqrt(w.v * w.v + 2.0 * zieh * ich)) / zieh; var hin_ := maxf(0.0, d + f[1]); var ta := hin_ / w.v if w.v >= vm else (sqrt(w.v * w.v + 2.0 * zieh * hin_) - w.v) / zieh
		for x: Wagen in auf[o]:
			if x == w or x.s - x.hinten > f[4] + .6: continue
			var davor: bool = x.s + x.bug < f[3] - .5                                             # steht noch vor der gemeinsamen Flaeche
			if w.vorgel > 0.0 and x.v < .1 and w.stand > 10.0: continue                            # verkeilt: vorbeitasten, wenn Blech an Blech Platz ist (_quer bremst sonst)
			if davor and (f[5] == 2.0 and x.v < .6 or x.schock > 0.0 or w.vorgel > 0.0 and x.v < .3): continue
			if (x.frei != o and x.frei2 != o) and f[5] != 1.0 and davor and (f[3] - x.s - x.bug) / maxf(x.v, .5) > tb: continue
			if x.v > 2.5 and x.a > -1.0 and ta > (f[4] + x.hinten - x.s) / x.v + 1.0: continue        # bis ich da bin, ist er durch
			return _nein(w, x)
		for x: Wagen in auf[netz.nach[o]]:                                                        # Heck haengt noch in der Kreuzung
			if x == w or x.pi < 1 or x.pfad[x.pi - 1] != o or netz.nach[o] == ziel: continue
			var rest := f[4] + x.hinten - x.s - netz.l[o]
			if rest > -.6 and (x.v < 2.5 or ta < rest / x.v + .8): return _nein(w, x)
		for x in _lange:                                                                          # Sattelzug oder Bus: das Ende kann noch zwei Kreuzungen weiter hinten sein
			if x == w or absf(x.p.x - w.p.x) + absf(x.p.z - w.p.z) > 60.0: continue
			var hin := x.s; var j := x.pi - 1
			while j >= 0 and hin < x.hinten + 1.0:
				hin += netz.l[x.pfad[j]]
				if x.pfad[j] == o and j < x.pi - 2 and f[4] + x.hinten - hin > -.6: return _nein(w, x)
				j -= 1
		for x: Wagen in kommt[o]:                                                                 # hat sich schon entschieden und kann nicht mehr halten
			if x == w or (x.frei != o and x.frei2 != o) or (w.frei == c or w.frei2 == c): continue
			var hin := _bis(x, o); var tx := (hin + f[3] - x.bug) / maxf(x.v + 1.5, 2.5); var tr := (hin + f[4] + x.hinten) / maxf((x.v + minf(x.v, netz.tempo(o, netz.l[o] * .5))) * .5, 2.0)
			if tb + .7 < tx or ta > tr + (1.8 if netz.nach[o] == ziel else .9): continue
			if w.vorgel > 0.0 and x.v < .1: x.frei = -1; x.frei2 = -1; continue
			return _nein(w, x)
		if f[5] == 1.0:
			var eng := .72 if geduld else 1.0; var dahin := .32 if netz.nach[o] == ziel else 0.0
			for x: Wagen in kommt[o]:
				if x == w or x.schock > 0.0 or x.laesst == w.nr and x.v < 6.0: continue
				if x.v < .5 and (x.warte > .3 or geduld): continue                                 # der wartet selbst
				var weg_ := _bis(x, o) + f[3] - x.bug; var vx := maxf(x.v, 2.0) if x.a <= .2 else maxf(x.v, 2.0) * .5 + minf(x.wunsch, x.v + 5.0) * .5; var tx := weg_ / vx; var tr := (weg_ + f[4] - f[3] + x.bug + x.hinten) / minf(vx, maxf((x.v + netz.tempo(o, netz.l[o] * .5)) * .5, 2.0))
				if tx < (tb + 1.1 + dahin * maxf(0.0, x.v - 5.0)) * eng and tr > ta - (1.4 if netz.nach[o] == ziel else .6):         # in dieselbe Strasse: nicht knapp hinter ihm, er koennte bremsen
					if w.warte > 5.0 and w.warte > 10.0 - 2.0 * _hinter_mir(w): _bitten(w, c)
					return _nein(w, x)
			for g: Dictionary in _gaeste:
				if int(g.spur) != netz.von[o] or float(g.tempo) < 1.5: continue
				if (netz.l[g.spur] - float(g.s) + f[3]) / float(g.tempo) < tb + 1.4: w.grund = -2; w.grund_art = 2; return false
	# Blaulicht hat immer Vorfahrt
	for g: Dictionary in _gaeste:
		if not g.sonder or float(g.tempo) < 3.0 or int(g.spur) == netz.von[c]: continue
		var q := netz.flach(c, netz._n[c] / 2) - (g.p as Vector2); var ab := q.length()
		if ab < 12.0 + float(g.tempo) * 3.0 and q.dot(g.h) > ab * .6: w.grund = -2; w.grund_art = 2; return false
	return true
func _nein(w: Wagen, x: Wagen) -> bool: w.grund = x.nr; w.grund_art = 2; return false

## Passt der Wagen (lang Meter) hinter die Verbindung an Stelle k seines Weges? Wer schon unterwegs dorthin ist, zaehlt mit.
func _raum(w: Wagen, k: int, lang: float) -> bool:
	if k < 0 or k + 1 >= w.pfad.size(): return true
	var belegt := 0.0
	for c in nz.hin[w.pfad[k + 1]]:
		for o: Wagen in auf[c]: if o != w: belegt += o.bug + o.hinten + 1.5
		for o: Wagen in kommt[c]: if o != w and (o.frei == c or o.frei2 == c): belegt += o.bug + o.hinten + 1.5
	return _hinten_frei(w, k + 1, lang + belegt)
func _hinten_frei(w: Wagen, i: int, lang: float) -> bool:
	var d := 0.0
	while i < w.pfad.size() and d < lang:
		for o: Wagen in auf[w.pfad[i]]: if o != w and o.v < 1.5 and o.a < .4 and d + o.s - o.hinten < lang: w.grund = o.nr; w.grund_art = 3; return false
		d += netz.l[w.pfad[i]]; i += 1
	return true
## Kreisverkehr: hinein nur, wenn die Bahn nicht voll ist und an der eigenen Ausfahrt Platz bleibt. So kommt jeder, der drin ist, auch wieder heraus.
func _kreis_frei(w: Wagen, k: int) -> bool:
	if k < 0: return true
	var nr := nz.ring_ein[w.pfad[k]]; var r: VNetz.Ring = nz.ringe[nr]; var raus := k + 1
	while raus < w.pfad.size() and nz.ring_von[w.pfad[raus]] == nr: raus += 1
	var aus := w.pfad[raus] if raus < w.pfad.size() else -1; var zahl := 0; var belegt := 0.0; var letzter := -1
	for t in r.teile: for o: Wagen in auf[t]:
		zahl += 1 if o.bug + o.hinten < 9.0 else 2; letzter = o.nr
		if aus >= 0 and o.pfad.find(aus, o.pi) >= 0: belegt += o.bug + o.hinten + 1.5
	for t in r.ein:
		for l: Array in [auf[t], kommt[t]]: for o: Wagen in l:
			if o == w or l == kommt[t] and (o.frei != t and o.frei2 != t): continue
			zahl += 1 if o.bug + o.hinten < 9.0 else 2; letzter = o.nr
			if aus >= 0 and o.pfad.find(aus, o.pi) >= 0: belegt += o.bug + o.hinten + 1.5
	if zahl >= r.plaetze: w.grund = letzter; w.grund_art = 2; return false
	if aus < 0: return true
	for o: Wagen in auf[aus]: belegt += o.bug + o.hinten + 1.5
	return _hinten_frei(w, raus + 1, w.bug + w.hinten + 1.0 + belegt)

## Wer sehr lange wartet, wird vorgelassen: der Querverkehr laesst fuer ein paar Sekunden eine Luecke
## Wie viele stehen hinter mir in der Schlange? Je laenger, desto eher wird man vorgelassen.
func _hinter_mir(w: Wagen) -> int:
	var z := 0; var t := w.teil()
	for o: Wagen in auf[t]: if o != w and o.s < w.s and o.v < .5: z += 1
	if netz.l[t] < 30.0 and t < netz.spuren: for c in nz.hin[t]: for l: Array in [auf[c], auf[netz.von[c]]]: for o: Wagen in l: if o.v < .5 and o.stand > 1.0 and netz.l[o.teil()] - o.s < 20.0: z += 1
	return z
func _bitten(w: Wagen, c: int) -> void:
	if _t < w.bitte_zu and _t > w.bitte_t + 1.0: return
	if _t >= w.bitte_zu: w.bitte_t = _t; w.bitte_zu = _t + 17.0; statistik.vortritt += 1
	if nz.ring_ein[c] >= 0:                                                                    # Kreisel: die Bahn bleibt frei, die anderen Einfahrten warten kurz
		for o in nz.ringe[nz.ring_ein[c]].ein: if o != c and (not _bitte.has(o) or _bitte[o][1] < _t): _bitte[o] = [w.nr, w.bitte_t + 12.0]
		return
	for f: PackedFloat32Array in netz.kf[c]:
		if f[5] != 1.0: continue
		var l := PackedInt32Array([int(f[0])]); if netz.l[netz.von[l[0]]] < 9.0: l.append_array(nz.hin[netz.von[l[0]]])      # doppelter Knoten: schon davor anhalten
		for o in l: if o != c and (not _bitte.has(o) or _bitte[o][1] < _t): _bitte[o] = [w.nr, w.bitte_t + 12.0]
## Geradeaus ist dicht: andere Strasse nehmen (nur Wagen ohne festen Weg)
func _umplanen(w: Wagen) -> void:
	if w.fest or w.teil() >= netz.spuren or w.has_meta("um") and float(w.get_meta("um")) > _t: return
	w.set_meta("um", _t + 12.0); var alt := w.pfad[w.pi + 1] if w.pi + 1 < w.pfad.size() else -1; var frei_: Array[int] = []
	for c in netz.nx[w.teil()]:
		if c == alt or not netz.gut[netz.nach[c]] or absf(netz.winkel[c]) > 130.0 or w.bug + w.hinten > 9.0 and absf(netz.winkel[c]) > 60.0: continue
		var steht := false
		for o: Wagen in auf[netz.nach[c]]: steht = steht or o.v < 1.0 and o.s - o.hinten < w.bug + w.hinten + 2.0
		if not steht: frei_.append(c)
	if frei_.is_empty(): return
	_abmelden(w); w.pfad = w.pfad.slice(0, w.pi + 1); w.pfad.append(frei_[_rng.randi() % frei_.size()]); w.frei = -1; w.frei2 = -1; statistik.umgeplant += 1; _verlaengern(w); _melden(w)

## Verklemmt? Einmal je Sekunde: Wer wartet auf wen? Schliesst sich der Kreis, bekommt der Geduldigste Vortritt.
## Hilft das nicht, wird einer der Beteiligten ausser Sicht herausgenommen (der Nachschub setzt ihn anderswo neu ein).
func _verklemmt() -> void:
	var steht := {}
	for w in wagen: if w.stand > 4.0: steht[w.nr] = w
	_lange = wagen.filter(func(x): return x.hinten > 6.0)
	for k in _bitte.keys(): if _bitte[k][1] < _t: _bitte.erase(k)
	var fertig := {}
	for nr: int in steht:
		if fertig.has(nr): continue
		var kette: Array[int] = []; var x := nr
		while steht.has(x) and not fertig.has(x): fertig[x] = true; kette.append(x); x = steht[x].grund
		var a := kette.find(x)
		if a < 0: continue
		var best: Wagen = null; statistik.knoten += 1
		for k in range(a, kette.size()): var w: Wagen = steht[kette[k]]; if w.grund_art in [2, 4] and w.vorgel <= 0.0 and (best == null or w.stand > best.stand): best = w
		if best: best.vorgel = 5.0
	for nr: int in steht:
		var w: Wagen = steht[nr]; var lim := 40.0 if w.grund != -2 else 120.0
		if w.stand < lim or w.fest and not w in _busse or w.halt_t > 0.0: continue
		var rot: bool = w.teil() < netz.spuren and _amp_i[w.teil()] >= 0 and w.stand < 90.0
		if rot or w.ab < 70.0 or _sichtbar(w.p): continue
		statistik.haenger += 1; weg(w); return                                                    # hoechstens einer je Sekunde, dann laeuft es meist wieder

func _haltestelle(w: Wagen, look: float, dt: float) -> float:
	if w.halt_t > 0.0:
		w.halt_t -= dt
		if w.halt_t <= 0.0: w.halt_i = w.get_meta("naechster_halt", -1); w.halt_t = 0.0
		return -3.0
	var d := -w.s
	for i in range(w.pi, mini(w.pfad.size(), w.pi + 8)):
		for k in w.halte.size():
			var h: Array = w.halte[k]
			if int(h[0]) != w.pfad[i] or k == w.halt_i: continue
			var x := d + float(h[1]) - w.bug * .6
			if x < -4.0 or x > look: continue
			w.vers_z = minf(.45, _halt_luft(h)) if x < 30.0 else 0.0
			if x < 1.2 and w.v < .3: w.halt_t = 8.5; w.set_meta("naechster_halt", k); w.vers_z = 0.0; Sfx.go("auto_tuer", w.p) if w.ab < 40.0 else null
			return _halten(w, x)
		d += netz.l[w.pfad[i]]
		if d > look: break
	w.vers_z = 0.0; return 99.0

## Wie weit darf der Bus an der Haltestelle nach rechts (Hauswand)?
func _halt_luft(h: Array) -> float:
	var k := "%d_%d" % [int(h[0]), int(h[1])]
	if not _gassen.has(k):
		var m := .45
		for ds: float in [-7.0, -3.0, 1.0, 5.0]:
			var s := clampf(float(h[1]) + ds, 0.0, netz.l[int(h[0])]); var ri := netz.richtung(int(h[0]), s); m = minf(m, nz.wand_rechts(netz.flach(int(h[0]), int(s * netz._st[int(h[0])])), Vector2(-ri.y, ri.x)) - 1.55)
		_gassen[k] = maxf(0.0, m)
	return _gassen[k]

# ================================================================ Mopeds, Streife, Fussgaenger
func _spieler_lesen(dt: float) -> void:
	hindernisse.clear(); _sp_t -= dt; var neu := _sp_t <= 0.0
	if neu: _sp_t = .2; _gaeste.clear()
	var b: Node3D = Game.player if Game.player and is_instance_valid(Game.player) else null
	if b and b.is_inside_tree() and b.get("st") != null:
		var st: Object = b.st; var q: Vector3 = st.transform.origin if st.get("transform") != null else b.global_position; var ve: Vector3 = st.velocity; var v2 := Vector2(ve.x, ve.z)
		if spieler.is_empty(): spieler = {spur = -1, s = 0.0, wild = 0.0, reihe = false}
		var vorn := Vector2(-st.transform.basis.z.x, -st.transform.basis.z.z).normalized(); spieler.p = Vector2(q.x, q.z); spieler.v = v2; spieler.y = q.y; spieler.tempo = v2.length()
		# Wheelie oder Schlangenlinie: Autos bleiben hinten und ueberholen nicht
		var nase: float = -st.transform.basis.z.y - (ve.y / maxf(spieler.tempo, 3.0)); spieler.wild = maxf(0.0, float(spieler.wild) - dt)
		if nase > .17 and spieler.tempo > 1.5 or absf(v2.dot(Vector2(-vorn.y, vorn.x))) > 1.4: spieler.wild = 2.5
		if neu:
			var ri := v2.normalized() if spieler.tempo > 1.0 else vorn; var g := _gast(spieler.p, ri, spieler.tempo, false); spieler.spur = g.spur; spieler.s = g.s; spieler.reihe = g.reihe
			if spieler.has("quer_p"): var se: float = absf(((spieler.p as Vector2) - (spieler.quer_p as Vector2)).dot(Vector2(-ri.y, ri.x))); if se > .28 and se < 4.0 and spieler.tempo > 2.0: spieler.wild = maxf(spieler.wild, 1.6)
			spieler.quer_p = spieler.p
		hindernisse.append([spieler.p, v2, .75 if not st.get("crashed") else 1.3, q.y, 0, spieler.reihe, float(spieler.wild) > 0.0])
	else: spieler = {}
	for m in get_tree().get_nodes_in_group("mitspieler") if is_inside_tree() else []:
		if not m is Node3D: continue
		var ve: Vector3 = m.get_meta("velocity", Vector3.ZERO); var p2 := Vector2(m.global_position.x, m.global_position.z); var v2 := Vector2(ve.x, ve.z)
		if neu: m.set_meta("reihe", _gast(p2, v2.normalized() if v2.length() > 1.0 else Vector2(-m.global_basis.z.x, -m.global_basis.z.z).normalized(), v2.length(), false).reihe)
		hindernisse.append([p2, v2, .75, m.global_position.y, 0, m.get_meta("reihe", false), false])
	if streife: for x: Node3D in streife.wagen:
		var h: Vector2 = x.h; var art := 2 if x.sonder else 1
		if neu: x.set_meta("reihe", _gast(x.p + h * 1.3, h, absf(float(x.v)), x.sonder).reihe)
		for u: float in [-.2, 1.3, 2.8]: hindernisse.append([x.p + h * u, h * float(x.v), 1.0, x.y, art, x.get_meta("reihe", false), false])
	for f: Array in fuss: hindernisse.append([f[0], f[1], .45, f[2], 3, false, false])

## Moped oder Streife auf dem Spurnetz einordnen. reihe = steht oder faehrt in der Schlange, vor einer Kreuzung oder an der Ampel: da wird nicht ueberholt
func _gast(p: Vector2, ri: Vector2, tempo: float, sonder: bool) -> Dictionary:
	var n := netz.naechste_spur(p, ri, 5.0, true); var g := {p = p, h = ri, tempo = tempo, sonder = sonder, spur = -1, s = 0.0, reihe = false}
	if not n.is_empty() and ri.dot(n.dir) > .3:
		g.spur = n.id; g.s = n.s; var rest := netz.l[n.id] - float(n.s)
		if rest < 22.0: for c in netz.nx[n.id]: if not (netz.kf[c] as Array).is_empty() or nz.ring_ein[c] >= 0: g.reihe = true
		if netz.teile[n.id].j or _amp_i[n.id] >= 0 and rest < 40.0: g.reihe = true
		for o: Wagen in auf[n.id]: if o.s > float(n.s) and o.s - o.hinten - float(n.s) < 12.0 + tempo and o.v < tempo + 2.0 and o.v < 6.0: g.reihe = true
	_gaeste.append(g); return g

func _im_weg(w: Wagen, dt: float, look: float) -> float:
	var acc := 99.0; var p2 := Vector2(w.p.x, w.p.z); var re := Vector2(-w.h.y, w.h.x); var halb := w.breit * .5; var ziel := 0.0; var platz := false; var haelt_auf := false; var dran := false
	for o: Array in hindernisse:
		var q: Vector2 = o[0] - p2; var dl := q.length_squared(); var weit := look + 14.0
		if dl > weit * weit or absf(float(o[3]) - w.p.y) > 4.0: continue
		var vor := q.dot(w.h); var ov: Vector2 = o[1]; var art := int(o[4]); var rad := float(o[2])
		if art == 2 and vor < 4.0 and vor > -75.0 and absf(q.dot(re)) < 9.0 and ov.dot(w.h) > 4.0: platz = true; continue      # Martinshorn von hinten: Platz machen
		if art == 2 and vor > 0.0 and vor < 60.0 and ov.dot(w.h) < -4.0: ziel = maxf(ziel, .6); acc = minf(acc, _idm(w, 8.0, 999.0, 0.0))      # kommt mit Blaulicht entgegen: rechts halten, langsamer
		var laengs := ov.dot(w.h)
		if w.ueber and art != 3 and vor > -w.hinten - 4.5 - maxf(0.0, laengs) * .35 and vor <= -.5 and absf(q.dot(re)) < 6.0:      # daneben oder knapp vorbei: erst mit Abstand wieder einscheren
			dran = true; ziel = minf(ziel, w.vers + q.dot(re) - (halb + rad + .95) if vor > -w.hinten - 1.0 else w.vers); continue
		if w.breit > 2.2 and art != 3 and laengs < -1.0 and vor > 0.0 and vor < 45.0 and absf(q.dot(re)) < 7.0: ziel = maxf(ziel, _wand_klemme(w, .45))      # Bus und Sattelzug halten sich bei Gegenverkehr rechts
		if vor < -w.hinten or (vor < -.5 and art != 0): continue
		# Weg vor dem Wagen abtasten (die Strasse ist krumm)
		var x := vor; var y := q.dot(re)
		if vor > 9.0:
			var bd := 1.0e9; var u := 6.0; var d := netz.l[w.teil()] - w.s; var i := w.pi
			while u < weit:
				while u > d and i + 1 < w.pfad.size(): i += 1; d += netz.l[w.pfad[i]]
				if u > d: break
				var sl := u - d + netz.l[w.pfad[i]]; var c := netz.flach(w.pfad[i], int(sl * netz._st[w.pfad[i]])); var e: Vector2 = (o[0] as Vector2) - c; var l2 := e.length_squared()
				if l2 < bd: var ri := netz.richtung(w.pfad[i], sl); bd = l2; x = u + e.dot(ri); y = e.dot(Vector2(-ri.y, ri.x)); laengs = ov.dot(ri)
				u += 5.0
			if bd > 90.0: continue
		else: y += w.vers                                                                       # beide Faelle: y = Abstand von der Fahrlinie
		var luft := x - w.bug - rad; var quer := y - w.vers; var eng := halb + rad + .22
		if absf(quer) > eng + 1.9 and art != 3 and not w.ueber: continue
		if art == 3: eng += .9
		if o[6]: eng += .55                                                                      # faehrt Schlangenlinien oder auf dem Hinterrad: mehr Platz lassen
		if luft < -.6 or absf(quer) >= eng:
			if absf(quer) < eng + .5 and luft > -w.hinten and luft < 22.0 and not w.ueber: ziel = -signf(quer) * .30; acc = minf(acc, _idm(w, 7.0 + absf(quer) * 3.0, 999.0, 0.0)) if art == 0 and laengs < -1.0 else acc      # eng, aber es passt: etwas zur Seite
			if not w.ueber or luft > 30.0 or luft < -w.hinten - w.bug: continue
		if laengs < -1.2 and not w.ueber:                                                        # kommt mir auf meiner Spur entgegen: bremsen, hoechstens an den rechten Rand, nie in die Gegenspur
			var t := maxf(luft, .1) / (w.v - laengs)
			if t < 3.4: acc = minf(acc, -7.5); ziel = .85 if quer < .5 else -.25; _hupen(w, 2.2)
			else: acc = minf(acc, -2.0)
			continue
		var g := _idm(w, 60.0, maxf(luft - (3.5 if o[6] else (.6 if o[5] or art == 3 or laengs > 4.0 else 1.9)), .1), maxf(0.0, laengs))      # hinter einem Stehenden Platz zum Ausscheren lassen
		if art == 3 and luft < 12.0: g = minf(g, _halten(w, maxf(0.0, luft - 2.2)))
		# Langsam oder steht: ueberholen, wenn die Gegenspur lange genug frei ist. Seitenabstand 1,5 m zum Moped.
		if art != 3 and laengs < maxf(2.5, w.wunsch * .68) and w.wunsch > 4.0 and luft < 28.0 + laengs * 1.5:
			var noetig := y - (halb + rad + (1.12 if art == 0 else .55)); var neben := absf(quer) >= eng and w.ueber
			if w.ueber:
				if luft > 1.5 and not _links_frei(w, luft, laengs, true): w.ueber = false                # Gegenverkehr taucht auf und ich bin noch dahinter: abbrechen
			elif noetig < -.4 and noetig > -4.1 and not o[5] and not o[6] and w.schock <= 0.0 and (w.block > .8 or laengs > 1.0 or luft > 3.0 and w.nerv > 2.0) and _links_frei(w, luft, laengs, false): w.ueber = true; statistik.ueberholt += 1
			if w.ueber:
				dran = true; ziel = minf(ziel, noetig); neben = neben or absf(quer) > halb + rad + .45
				g = _idm(w, maxf(laengs + 5.5, minf(w.wunsch, 9.0)), 999.0, 0.0) if neben else (_idm(w, laengs + 2.2 if luft < 6.0 else laengs + 4.0, 999.0, 0.0) if luft > .3 or absf(quer) > halb + .6 else _halten(w, 0.0))
				if absf(quer) < halb + rad - .1 and luft < 2.0: g = minf(g, -5.0)                       # zieht mir vor die Haube
		if art == 0 and luft < 9.0 and laengs < 2.2 and w.v < 2.5 and not w.ueber: haelt_auf = true
		if art == 0 and g < -6.0 and w.v > 5.0: _hupen(w, 3.0)
		acc = minf(acc, g)
		if w.v < .5 and luft < 6.0: w.grund = -2; w.grund_art = 1
	# Drei Sekunden Geduld, dann wird gehupt (an Kreuzung und Ampel spaeter: da wartet man eben)
	w.nerv = w.nerv + dt if haelt_auf else maxf(0.0, w.nerv - dt * 2.0)
	if haelt_auf and w.nerv > (3.0 if spieler.is_empty() or not spieler.reihe else 9.0): _hupen(w, _rng.randf_range(3.5, 7.0))
	if w.ueber and not dran: w.ueber = false
	if platz: ziel = maxf(ziel, .85) if not w.ueber else ziel; acc = minf(acc, _idm(w, 3.5 if w.teil() < netz.spuren else 8.0, 999.0, 0.0))
	if w.halt_t <= 0.0 and (w.halte.is_empty() or w.weich != 0.0) or ziel != 0.0: w.vers_z = clampf(ziel if ziel != 0.0 else w.weich, -4.1, .9)
	return acc

## Reicht die freie Gegenspur zum Ueberholen? luft = Abstand zum Hindernis, vo = dessen Tempo. laeuft = schon ausgeschert (dann zaehlt nur, was wirklich kommt)
func _links_frei(w: Wagen, luft: float, vo: float, laeuft: bool) -> bool:
	var t := w.teil()
	if t >= netz.spuren: return laeuft
	if str(netz.teile[t].k).begins_with("motorway") or netz.teile[t].j: return false
	var dv := maxf(3.0, minf(w.wunsch, vo + 6.0) - vo); var dauer := (maxf(0.0, luft) + w.bug + w.hinten + 5.0) / dv + (.8 if w.v > 2.0 else 2.2); var strecke := (vo + dv) * dauer
	if dauer > 11.0: return false
	if not laeuft and netz.l[t] - w.s < strecke + 6.0:                                             # nicht in eine Kreuzung hinein
		var c := w.pfad[w.pi + 1] if w.pi + 1 < w.pfad.size() else -1
		if c < 0 or not (netz.kf[c] as Array).is_empty() or nz.ring_ein[c] >= 0: return false
	if not laeuft and nz.zone[t].any(func(z): return z[5] == 0.0 and z[1] > w.s and z[0] < w.s + strecke): return false      # Engstelle
	var weit := strecke + (netz.tempo(t, w.s) + 1.0) * dauer + 8.0
	if laeuft: weit = (w.v + 14.0) * (maxf(0.0, luft) + w.bug + w.hinten) / dv
	# Gegenspuren entlang des eigenen Weges absuchen
	var d := -w.s; var i := w.pi; var gegen_da := false
	while i < w.pfad.size() and d < weit:
		var x := w.pfad[i]
		if x < netz.spuren:
			var g := nz.gegen(netz, x)
			if g < 0 and i == w.pi: return false
			if g >= 0:
				gegen_da = true
				for o: Wagen in auf[g]: var ab := d + netz.l[x] - o.s; if ab > -w.hinten - 4.0 and ab < weit and o.stand < 6.0: return false
				for c in nz.hin[g]: for o: Wagen in auf[c]: if d + netz.l[x] < weit: return false
		d += netz.l[x]; i += 1
	if not gegen_da: return false
	for o: Wagen in auf[t]: if o != w and o.ueber and absf(o.s - w.s) < 40.0: return false             # einer reicht
	for o: Wagen in auf[t]: if o != w and o.s > w.s and o.s - w.s < luft + 16.0 + strecke * .5 and o.v < vo + 3.0: return false      # vorne ist kein Platz zum Einscheren
	var p2 := Vector2(w.p.x, w.p.z)
	for o: Array in hindernisse: var q: Vector2 = o[0] - p2; if (o[1] as Vector2).dot(w.h) < -1.5 and q.dot(w.h) > 0.0 and q.length() < weit * .8: return false
	return true

func _hupen(w: Wagen, pause: float) -> void:
	if w.hupe_t > 0.0: return
	w.hupe_t = pause; statistik.hupen += 1
	if w.ab < 160.0 and bilder: Sfx.go("lkw_hupe" if w.art in ["zugmaschine", "bus"] else ("auto_hupe_tief" if w.nr % 3 == 0 else "auto_hupe"), w.p, 0.0, .94 + .12 * w.zufall)

## Das Moped ist in den Wagen gefahren
func getroffen(w: Wagen, staerke: float, richtung := Vector2.ZERO) -> void:
	statistik.treffer += 1; w.schock = clampf(2.5 + staerke * .6, 3.0, 9.0); w.roll_v += richtung.dot(Vector2(-w.h.y, w.h.x)) * staerke * .10; w.nick_v += richtung.dot(w.h) * staerke * .06; w.hupe_t = 0.0; _hupen(w, 6.0); treffer.emit(w, staerke)
	if get_parent().has_method("rempler"): get_parent().rempler(staerke, w.p)

# ================================================================ Lage im Raum
func _auf(w: Wagen, ds: float) -> Vector3:
	var s := w.s + ds; var i := w.pi
	while s < 0.0 and i > 0: i -= 1; s += netz.l[w.pfad[i]]
	while s > netz.l[w.pfad[i]] and i + 1 < w.pfad.size(): s -= netz.l[w.pfad[i]]; i += 1
	if s < 0.0: var r := netz.richtung(w.pfad[i], 0.0); return netz.ort(w.pfad[i], 0.0) + Vector3(r.x, 0, r.y) * s
	return netz.ort(w.pfad[i], s)

func _stellen(w: Wagen, dt: float, sofort := false) -> void:
	var vo := _auf(w, w.rs); var hi := _auf(w, -w.rs); var f := vo - hi
	if f.length_squared() < .01: f = Vector3(w.h.x, 0, w.h.y)
	f = f.normalized(); var h2 := Vector2(f.x, f.z).normalized(); var alt := w.h
	if absf(w.vers) > .01:
		var r2 := Vector3(-h2.y, 0, h2.x); vo += r2 * w.vers; hi += r2 * w.vers; var z := clampf((w.vers_z - w.vers), -1.0, 1.0) * clampf(w.v * .28, 0.0, 1.0) * 2.6 / maxf(w.v, 3.0); h2 = h2.rotated(clampf(z, -.22, .22)); f = Vector3(h2.x * sqrt(1.0 - f.y * f.y), f.y, h2.y * sqrt(1.0 - f.y * f.y))
	w.h = h2; w.p = (vo + hi) * .5; var qn := netz.quer(w.teil(), w.s); var re := Vector3(-h2.y, qn, h2.x).normalized(); var up := re.cross(f).normalized(); w.xf = Transform3D(Basis(f.cross(up), up, -f), w.p); w.ab = w.p.distance_to(kamera)
	if w.anh:
		var x := w.anh; var kupp := Vector2(w.p.x, w.p.z) - h2 * x.vorn
		if sofort or x.q == Vector2.ZERO or x.q.distance_to(kupp) > x.achse * 1.6: var e := _auf(w, -x.vorn - x.achse); x.q = Vector2(e.x, e.z)
		x.h = (kupp - x.q).normalized(); x.q = kupp - x.h * x.achse; var yk := w.p.y - f.y * x.vorn; var ya := _auf(w, -x.vorn - x.achse).y; var ff := Vector3(x.h.x, (yk - ya) / x.achse, x.h.y).normalized(); var rr := Vector3(-x.h.y, 0, x.h.x); x.xf = Transform3D(Basis(rr, rr.cross(ff).normalized(), -ff).orthonormalized(), Vector3(kupp.x, yk, kupp.y))
	if w.nah and dt > 0.0:
		# Federung: nicken beim Bremsen, neigen in Kurven, nachschwingen nach einem Stoss
		var gier := alt.angle_to(h2) / dt; w.gier += (gier - w.gier) * minf(1.0, dt * 8.0); var sn := -w.a_ist * .0085 * (1.0 if w.v > .1 else .3); var sr := clampf(w.gier * w.v * .0075, -.06, .06); var schw := .75 if w.art in ["zugmaschine", "bus"] else 1.0
		w.nick_v += ((sn - w.nick) * 62.0 - w.nick_v * 8.5) * dt * schw; w.nick += w.nick_v * dt; w.roll_v += ((sr - w.roll) * 55.0 - w.roll_v * 7.0) * dt * schw; w.roll += w.roll_v * dt
		w.lenk = lerpf(w.lenk, clampf(h2.angle_to(netz.richtung(w.teil(), minf(w.s + w.rs, netz.l[w.teil()]))) * 1.7 + w.gier * w.rs * 1.2 / maxf(w.v, 2.0), -.6, .6), minf(1.0, dt * 8.0))

# ================================================================ Nachschub
func _tagfaktor() -> float:
	if stunde < 5.0 or stunde > 23.0: return .30
	if stunde > 6.0 and stunde < 9.0 or stunde > 15.0 and stunde < 19.0: return 1.0
	return .55 if stunde > 21.0 or stunde < 6.0 else .85
func _art_wuerfeln(k: String, li: int) -> String:
	var z := _rng.randf()
	if k == "motorway":
		if li == 0 and z < .42: return "zugmaschine"
		z = _rng.randf()
	elif k in ["secondary", "tertiary"]:
		if z < .045 and wagen.filter(func(x): return x.art == "zugmaschine" and not netz.art(x.teil()).begins_with("motorway")).size() < 2: return "zugmaschine"
		if z < .075 and stunde > 6.5 and stunde < 21.0 and not wagen.any(func(x): return x.art == "traktor"): return "traktor"
	z = _rng.randf()
	return "klein" if z < .19 else ("kompakt" if z < .43 else ("kombi" if z < .64 else ("suv" if z < .80 else ("limo" if z < .90 else ("transporter" if z < .985 else "oldie")))))

func _sichtbar(q: Vector3) -> bool:
	var d := q - kamera; var l := d.length(); return l < 290.0 and d.dot(blick) / maxf(l, .1) > .25
## Freie Stelle? Kein Wagen quer in der Naehe, in derselben Richtung genug Weg zum Bremsen (Sattelzuege sind lang)
func _platz(t: int, s: float, lang: float) -> bool:
	var q := netz.ort(t, s); var ri := netz.richtung(t, s); var weit := lang + 26.0 if not _erst else lang + 8.0
	for x in wagen:
		var dx := x.p.x - q.x; var dz := x.p.z - q.z
		if absf(dx) > weit or absf(dz) > weit: continue
		var d2 := dx * dx + dz * dz
		if d2 < 196.0 or d2 < weit * weit and x.h.dot(ri) > .2: return false
	return true

## Tempo beim Einsetzen: bis zur naechsten Kreuzung bleiben 4,5 s, damit die anderen ihn kommen sehen
func _anlauf(t: int, s: float) -> float:
	var v := netz.tempo(t, s) * .85; var rest := netz.l[t] - s
	for c in netz.nx[t]: if not (netz.kf[c] as Array).is_empty() or nz.ring_ein[c] >= 0: return minf(v, (rest - 5.0) / 4.5)
	return v

func _nachschub() -> void:
	var soll := int(round(clampf(dichte, 0.0, 1.0) * HOECHSTENS * _tagfaktor())); var a8 := 0; var ort := 0
	for i in range(wagen.size() - 1, -1, -1):
		var w := wagen[i]; var bahn := netz._autobahn(w.teil())
		if w.fest: continue
		if w.ab > (R_WEG_A8 if bahn else R_WEG): weg(w); continue
		if bahn: a8 += 1
		else: ort += 1
	var nah8 := 9999.0; var k2 := Vector2(kamera.x, kamera.z)
	for m in _a8_mitte: nah8 = minf(nah8, m.distance_to(k2))
	var soll8 := 0 if nah8 > 800.0 else int(soll * (.80 if nah8 < 300.0 else (.55 if nah8 < 500.0 else .28))); var n := 60 if _erst else 2
	for _v in n:
		if a8 < soll8 and a8 + ort < HOECHSTENS and (_erst or _rng.randf() < .6):
			var t := _a8[_rng.randi() % _a8.size()]; var s := _rng.randf() * netz.l[t]
			if not _erst and netz.teile[t].ein and _rng.randf() < .7: s = 8.0
			var q := netz.ort(t, s)
			if (_erst or q.distance_to(kamera) > 330.0 or not _sichtbar(q) and q.distance_to(kamera) > 80.0) and q.distance_to(kamera) < R_WEG_A8 - 80.0:
				var art := _art_wuerfeln("motorway", int(netz.teile[t].li))
				if _platz(t, s, 34.0): var w := setze(art, t, s, {stil = _rng.randf_range(.80, .92) + .11 * int(netz.teile[t].li)}); a8 += 1; w.ab = q.distance_to(kamera)
		if ort < soll - soll8 / 2 and a8 + ort < HOECHSTENS:
			var r := (20.0 if _erst else 85.0) + (330.0 if _erst else 290.0) * pow(_rng.randf(), 1.35); var m := k2 + Vector2.from_angle(_rng.randf() * TAU) * r; var u := netz.umkreis(m, 20.0)
			if u.is_empty(): continue
			var j := (_rng.randi() % (u.size() / 2)) * 2; var t := u[j]; var tt: Dictionary = netz.teile[t]; var k := str(tt.k)
			if not netz.gut[t] or k == "motorway" or tt.j or tt.schmal or netz.l[t] < 14.0: continue
			if _rng.randf() > ({secondary = 1.0, tertiary = .8, residential = .38, motorway_link = .5}.get(k, .05) as float): continue
			var s := clampf(u[j + 1] / netz._st[t], 5.0, netz.l[t] - 5.0); var q := netz.ort(t, s); var d := q.distance_to(kamera)
			if not _erst and (d < 75.0 or _sichtbar(q)): continue
			if spieler and (spieler.p as Vector2).distance_to(Vector2(q.x, q.z)) < 40.0: continue
			var v0 := _anlauf(t, s)
			if v0 > 3.5 and _platz(t, s, 22.0):
				var art_ := _art_wuerfeln(k, 0); var hier := netz.ort(t, s)
				if art_ in ["zugmaschine", "traktor"] and (s < 20.0 or wagen.any(func(x): return x.bug + x.hinten > 9.0 and x.p.distance_squared_to(hier) < 3600.0)): art_ = "kombi"      # Gespanne nur auf gestreckter Bahn und nicht neben einem anderen langen Wagen
				setze(art_, t, s, {v = v0}); ort += 1
	_erst = false
	# Buslinie: ein Wagen, bei viel Verkehr zwei; er faehrt immer, auch weit weg
	var lin := nz.bus
	if lin.size() > 4 and dichte > .05 and _busse.size() < (2 if dichte > .55 else 1) and Kat.da("bus") and stunde > 5.0 and stunde < 23.8:
		var ab := 0 if _busse.is_empty() else lin.size() / 2; ab -= ab % 2 if int(lin[0]) < netz.spuren else 0
		while ab < lin.size() - 1 and int(lin[ab]) >= netz.spuren: ab += 1
		var r := PackedInt32Array(); for i in lin.size(): r.append(int(lin[(ab + i) % lin.size()]))
		if _platz(r[0], netz.l[r[0]] * .5, 20.0) and not _sichtbar(netz.ort(r[0], 0.0)):
			var w := setze("bus", r[0], netz.l[r[0]] * .5, {teile = r, kreis = true, farbe = 19})
			if w: w.set_meta("runde", r); w.halte = netz.bus.halte; _busse.append(w)

# ================================================================ Darstellung
func _daten(w: Wagen) -> Color: return Color(w.farbe, w.kz, w.bits, w.zufall)
func _zeichnen(dt: float) -> void:
	for e: Array in _mm.values(): e[2] = 0; e[3] = 0
	for w in wagen:
		var nah := w.ab < R_NAH + (3.0 if w.nah else 0.0)
		if nah:
			if w.nah == null: _nah_holen(w)
			w.nah.transform = w.xf; w.nah.bits = w.bits; w.nah.koerper.transform = Transform3D(Basis(Vector3.RIGHT, w.nick) * Basis(Vector3.BACK, w.roll), Vector3.ZERO); w.nah.rollen(w.v * dt, w.lenk)
		else:
			if w.nah: _nah_weg(w)
			if _mm.has(w.art): _reihe(_mm[w.art], w.ab, w.xf, _daten(w))
		if w.anh:
			var x := w.anh; var dx := x.xf.origin.distance_to(kamera)
			if dx < R_NAH + 6.0:
				if x.nah == null: x.nah = _pool_holen(x.art); x.nah.umfaerben(w.farbe, w.kz, w.zufall)
				x.nah.transform = x.xf; x.nah.bits = w.bits; x.nah.rollen(w.v * dt, 0.0)
			else:
				if x.nah: _pool_zurueck(x.nah); x.nah = null
				if _mm.has(x.art): _reihe(_mm[x.art], dx, x.xf, _daten(w))
	for e: Array in _mm.values():
		(e[0] as MultiMesh).visible_instance_count = e[2]; (e[1] as MultiMesh).visible_instance_count = e[3]
	if nacht or _licht_t > 0.0:
		_licht_t -= dt
		if _licht_t <= 0.0:                                                                  # Scheinwerferlicht nur bei den sechs naechsten
			_licht_t = .25; var l := wagen.filter(func(x): return x.nah != null); l.sort_custom(func(a, b): return a.ab < b.ab)
			for i in l.size(): l[i].nah.scheinwerfer(nacht and i < 6)
			if not nacht: _licht_t = 0.0
func _reihe(e: Array, ab: float, xf: Transform3D, c: Color) -> void:
	var k := 0 if ab < R_MITTE else 1; var n: int = e[2 + k]; var mm: MultiMesh = e[k]
	if n >= mm.instance_count: return
	mm.set_instance_transform(n, xf); mm.set_instance_custom_data(n, c); e[2 + k] = n + 1
func _pool_holen(art: String) -> Node3D:
	var l: Array = _pool.get(art, []); var f: Node3D
	if l.is_empty(): f = Fz.new(); f.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(f); f.setup(art, 3, 0, .3, true, true)
	else: f = l.pop_back(); f.visible = true
	return f
func _pool_zurueck(f: Node3D) -> void:
	f.visible = false; f.scheinwerfer(false)
	if not _pool.has(f.art): _pool[f.art] = []
	_pool[f.art].append(f)
func _nah_holen(w: Wagen) -> void:
	w.nah = _pool_holen(w.art); w.nah.umfaerben(w.farbe, w.kz, w.zufall); w.nick = 0.0; w.roll = 0.0; w.nick_v = 0.0; w.roll_v = 0.0
	if nacht: _licht_t = minf(_licht_t, .05)
func _nah_weg(w: Wagen) -> void:
	if w.nah: _pool_zurueck(w.nah); w.nah = null
	if w.anh and w.anh.nah: _pool_zurueck(w.anh.nah); w.anh.nah = null

# ================================================================ Koerper zum Anstossen
func _kasten(info: Dictionary, art: String) -> AnimatableBody3D:
	var l: Array = _kpool.get(art, [])
	if not l.is_empty(): var a: AnimatableBody3D = l.pop_back(); add_child(a); return a
	var b := AnimatableBody3D.new(); b.collision_layer = 8; b.collision_mask = 0; b.sync_to_physics = false; b.set_meta("surface", "metal"); b.set_meta("velocity", Vector3.ZERO); b.set_meta("auto", art)
	var bu := float(info.bug); var he := float(info.heck); var h := float(info.H); var br := float(info.B); var gross: bool = h > 2.2
	var k: Array = [[Vector3(br - .06, h - .5, bu + he - .1), Vector3(0, (h + .5) * .5, (he - bu) * .5)]] if gross else [[Vector3(br - .06, .62, bu + he - .12), Vector3(0, .56, (he - bu) * .5)], [Vector3(br - .32, h - .87, (bu + he) * .56), Vector3(0, .87 + (h - .87) * .5, (he - bu) * .5 + .25)]]
	for f: Array in k: var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = f[0]; c.shape = x; c.position = f[1]; b.add_child(c)
	add_child(b); return b
## Fuer parkend.gd: Kasten leihen und zurueckgeben
func kasten(art: String) -> AnimatableBody3D: var b := _kasten(Kat.info(art), art); b.remove_meta("wagen"); return b
func kasten_zurueck(art: String, b: Node) -> void:
	if not _kpool.has(art): _kpool[art] = []
	b.remove_meta("parkend"); remove_child(b); _kpool[art].append(b)
func _koerper_weg(w: Wagen) -> void:
	for x: Array in [[w.koerper, w.art], [w.anh.koerper if w.anh else null, w.anh.art if w.anh else ""]]:
		if x[0] == null: continue
		if not _kpool.has(x[1]): _kpool[x[1]] = []
		remove_child(x[0]); _kpool[x[1]].append(x[0])
	w.koerper = null
	if w.anh: w.anh.koerper = null
func _exit_tree() -> void:
	for l: Array in _kpool.values(): for b: Node in l: if is_instance_valid(b) and not b.is_inside_tree(): b.queue_free()

func _physics_process(dt: float) -> void:
	if spieler.is_empty(): return
	var sp: Vector2 = spieler.p
	for w in wagen:
		var p2 := Vector2(w.p.x, w.p.z); var d := p2.distance_to(sp); var nah := d < R_KOERPER + (6.0 if w.koerper else 0.0)
		if not nah:
			if w.koerper: _koerper_weg(w)
			continue
		var ve := Vector3(w.h.x, 0, w.h.y) * w.v; ve.y = -w.xf.basis.z.y * w.v
		if w.koerper == null: w.koerper = _kasten(w.info, w.art); w.koerper.set_meta("wagen", w); w.koerper.global_transform = w.xf; w.koerper.reset_physics_interpolation()
		var q := w.koerper.global_position + ve * dt; q = q.lerp(w.p, .12) if q.distance_squared_to(w.p) < 9.0 else w.p; w.koerper.global_transform = Transform3D(w.xf.basis, q); w.koerper.set_meta("velocity", ve)
		if w.anh:
			if w.anh.koerper == null: w.anh.koerper = _kasten(w.anh.info, w.anh.art); w.anh.koerper.set_meta("wagen", w)
			w.anh.koerper.global_transform = w.anh.xf; w.anh.koerper.set_meta("velocity", ve)
		# Beruehrung
		if d > 12.0 or absf(float(spieler.y) - w.p.y) > 1.9: continue
		var e := sp - Vector2(q.x, q.z); var vor := e.dot(w.h); var quer := e.dot(Vector2(-w.h.y, w.h.x)); var rel: Vector2 = (spieler.v as Vector2) - w.h * w.v; var al := vor < w.bug + .55 and vor > -w.heck - .55; var aq := absf(quer) - w.breit * .5
		if al and aq < .42 and w.schock <= 0.0:
			var no := Vector2(-w.h.y, w.h.x) * signf(quer) if absf(quer) / w.breit > absf(vor) / (w.bug + w.heck) else w.h * signf(vor); var st := -rel.dot(no)
			if st > 1.4: getroffen(w, st, -no)

# ================================================================ Toene: die vier naechsten Wagen bekommen Motor und Reifen
func _toene(dt: float) -> void:
	_ton_t -= dt
	if _ton_t > 0.0: return
	_ton_t = .08
	if _ton.is_empty():
		if Sfx.inst == null: _ton_t = 1.0; return
		for i in 4:
			var h := Node3D.new(); add_child(h); _ton.append({n = h, w = null, m = null, r = null, art = ""})
	var l := wagen.filter(func(x): return x.ab < 75.0); l.sort_custom(func(a, b): return a.ab < b.ab); l = l.slice(0, 4)
	for t: Dictionary in _ton: if t.w and not t.w in l: _still(t)
	for w: Wagen in l:
		if w.a_ist < -4.5 and w.v > 3.0 and not w.get_meta("quietscht", false): w.set_meta("quietscht", true); Sfx.go("auto_bremsen", w.p, -4.0, .94 + .12 * w.zufall)
		elif w.a_ist > -1.0 and w.get_meta("quietscht", false): w.set_meta("quietscht", false)
		var da := false
		for t: Dictionary in _ton: if t.w == w: da = true
		if not da: for t: Dictionary in _ton: if t.w == null: t.w = w; var kl := "auto_lkw" if w.art in ["zugmaschine", "bus", "traktor"] else ("auto_diesel" if w.nr % 3 == 0 or w.art == "transporter" else "auto_benzin"); t.m = Sfx.loop(kl, t.n); t.r = Sfx.loop("auto_rollen", t.n); break
	for t: Dictionary in _ton:
		if t.w == null: continue
		var w: Wagen = t.w; t.n.position = w.p + Vector3(0, .6, 0); var f := clampf(w.v / 14.0, 0.0, 1.6); var stufe := fposmod(w.v, 7.0) / 7.0
		if t.m: t.m.pitch_scale = .72 + .22 * f + .34 * stufe * clampf(w.v * .4, 0.0, 1.0); t.m.volume_db = -11.0 + 5.0 * f + (3.0 if w.a_ist > .5 else 0.0)
		if t.r: t.r.pitch_scale = .7 + .32 * f; t.r.volume_db = -40.0 + 34.0 * clampf(f, 0.0, 1.0) + naesse * 4.0
func _still(t: Dictionary) -> void:
	for k: String in ["m", "r"]: if t[k] and is_instance_valid(t[k]): t[k].queue_free()
	t.w = null; t.m = null; t.r = null
