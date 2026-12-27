extends SceneTree
## PRUEFSTAND SPRECHEN ohne Mikrofon und ohne Lautsprecher, mit gerechneter Uhr (schneller als echt). Testsprache laeuft durch den ganzen Weg:
## Mikrofonsignal 48 kHz -> Tonfaden des Sprechers -> Netz (Verzug, Zittern, Verlust, Umsortieren) -> Gastgeber verteilt -> Tonfaden des Hoerers -> Abspieler -> WAV
## teil=netz: dasselbe mit echten Prozessen, echtem ENet, echter 3D-Wiedergabe (Dummy-Treiber) und einer kuenstlich schlechten Strecke dazwischen: leute=2..8, dazu Entfernung, Regel und Stummschalten
##   godot --headless --path . --script dev/test_stimme.gd -- [teil=weg|pult|muell|alle|geraet|netz] [wav=/pfad/16k.wav,...] [aus=/ordner] [verzug=150] [zittern=25] [verlust=5] [rate=48000] [leute=2]
const F := preload("res://scripts/net/stimme_faden.gd")
const Kode := preload("res://scripts/net/stimme_kode.gd")
var fehler := 0; var o := {teil = "alle", wav = "", aus = "", verzug = "150", zittern = "25", verlust = "5", rate = "48000", leute = "2", rolle = "", port = "25910", t0 = "0", tor = "0", ordner = ""}
func pruefe(ok: bool, t: String) -> void: print(("  ok      " if ok else "  FEHLER  ") + t); fehler += int(not ok)

## Tut so, als waere er AudioStreamGeneratorPlayback: spielt in Haeppchen ab wie der echte Tontreiber
class Abspieler:
	const GR := 4095
	var puffer := PackedFloat32Array(); var aus := PackedFloat32Array(); var leer := 0; var _t := -1.0; var _rest := 0.0; var an := false
	func get_frames_available() -> int: return GR - puffer.size()
	func push_buffer(f: PackedVector2Array) -> bool:
		for v in f: puffer.append(v.x)
		return true
	func spiele(t: float) -> void:
		if _t < 0.0: _t = t
		while t - _t >= 11.6:
			_t += 11.6; _rest += 11.6 * 16.0; var n := int(_rest); _rest -= n; var g := mini(n, puffer.size()); aus.append_array(puffer.slice(0, g)); puffer = puffer.slice(g)
			if g < n: var z := PackedFloat32Array(); z.resize(n - g); z.fill(0.0); aus.append_array(z); if an: leer += n - g

func _initialize() -> void:
	Kode.vorbereiten(); for a in OS.get_cmdline_user_args(): var k := a.get_slice("=", 0); if o.has(k): o[k] = a.substr(k.length() + 1)
	if o.teil == "netz": _netz.call_deferred(); return
	if o.teil == "geraet": _geraet.call_deferred(); return
	for t: String in (["pult", "weg", "muell"] if o.teil == "alle" else [o.teil]): print("--- ", t); call("teil_" + t)
	if o.teil == "alle": _geraet.call_deferred(); return
	print("stimme: ", "ALLES GUT" if fehler == 0 else "%d FEHLER" % fehler); quit(1 if fehler else 0)

static func lies(p: String) -> PackedFloat32Array:
	var w := AudioStreamWAV.load_from_file(p); var x := PackedFloat32Array(); if w == null: return x
	var d := w.data; x.resize(d.size() / 2); for i in x.size(): x[i] = d.decode_s16(i * 2) / 32768.0
	return x
static func schreib(p: String, x: PackedFloat32Array) -> void:
	var r := PackedByteArray(); r.resize(x.size() * 2); for i in x.size(): r.encode_s16(i * 2, clampi(roundi(x[i] * 32767.0), -32768, 32767))
	var v := AudioStreamWAV.new(); v.format = AudioStreamWAV.FORMAT_16_BITS; v.mix_rate = 16000; v.data = r; v.save_to_wav(p)
## Selbst gemachte "Sprache": Stimmbaender mit wandernder Hoehe durch drei Formanten, Silben mit Pausen, dazwischen Zischlaute
static func silben(sek: float, hoehe := 120.0, saat := 1) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new(); rng.seed = saat; var x := PackedFloat32Array(); var n := int(sek * 16000); x.resize(n); var ph := 0.0; var i := 0
	var fo := [[700, 1200, 2600], [350, 2100, 2900], [400, 850, 2500], [500, 1750, 2500], [320, 750, 2300]]
	while i < n:
		var l := rng.randi_range(1900, 4200); var a: Array = fo[rng.randi() % 5]; var z := rng.randf() < .3; var st := []
		for f: float in a: st.append([2.0 * .975 * cos(TAU * f / 16000.0), -.975 * .975, 0.0, 0.0])
		var h := hoehe * rng.randf_range(.85, 1.25)
		for k in l:
			if i >= n: break
			var u := k / float(l); var q := 0.0; ph += h * (1.0 + .12 * sin(PI * u)) / 16000.0
			if ph >= 1.0: ph -= 1.0; q = 1.0
			q = rng.randf_range(-.12, .12) if z and u < .3 else q + rng.randf_range(-.01, .01); var s := 0.0
			for r: Array in st: var y: float = q + r[0] * r[2] + r[1] * r[3]; r[3] = r[2]; r[2] = y; s += y
			x[i] = s * .055 * sin(PI * minf(1.0, u * 1.02)) * (1.6 if z and u < .3 else 1.0); i += 1
		i += rng.randi_range(300, 1500) if rng.randf() < .7 else rng.randi_range(5000, 9000)
	return x
## 16 kHz -> Takt des Mikrofons, stereo, mit leisem Rauschen (ein echtes Mikrofon ist nie ganz still)
static func mikro(x: PackedFloat32Array, rate: int, laut := 1.0, rausch := .0006) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 5; var n := int(x.size() * float(rate) / 16000.0) - rate / 100; var y := PackedVector2Array(); y.resize(n); var v := 16000.0 / rate
	for i in n:
		var p := i * v; var k := int(p); var f := p - k; var a := x[maxi(0, k - 1)]; var b := x[k]; var c := x[mini(x.size() - 1, k + 1)]; var d := x[mini(x.size() - 1, k + 2)]
		var w := (b + .5 * f * (c - a + f * (2.0 * a - 5.0 * b + 4.0 * c - d + f * (3.0 * (b - c) + d - a)))) * laut + rng.randf_range(-rausch, rausch); y[i] = Vector2(w, w)
	return y
func stimmen() -> Array:
	var l := []
	for p: String in str(o.wav).split(",", false): l.append(lies(p))
	if l.is_empty(): l = [silben(6.0, 115.0, 1), silben(6.0, 195.0, 2)]
	return l
static func db(x: PackedFloat32Array, a := 0, b := -1) -> float:
	var s := 0.0; b = x.size() if b < 0 else mini(b, x.size())
	for i in range(a, b): s += x[i] * x[i]
	return 10.0 * log(s / maxi(1, b - a) + 1e-12) / log(10.0)
## Huellkurve (5 ms) und groesste Aehnlichkeit: [Versatz ms, Wert]
static func versatz(a: PackedFloat32Array, b: PackedFloat32Array, bis := 700) -> Array:
	var e: Array[PackedFloat32Array] = []
	for x: PackedFloat32Array in [a, b]:
		var y := PackedFloat32Array()
		for i in x.size() / 80:
			var s := 0.0
			for k in range(i * 80, i * 80 + 80, 2): s += absf(x[k])
			y.append(sqrt(s))
		e.append(y)
	var best := [0, -1.0]; for v in bis / 5:
		var s := 0.0; var m := 0.0; var n2 := 0.0; var ma := 0.0; var mb := 0.0; var n := mini(e[0].size(), e[1].size() - v); if n < 100: break
		for i in n: ma += e[0][i]; mb += e[1][i + v]
		ma /= n; mb /= n
		for i in n: var p: float = e[0][i] - ma; var q: float = e[1][i + v] - mb; s += p * q; m += p * p; n2 += q * q
		var c := s / sqrt(m * n2 + 1e-12); if c > best[1]: best = [v * 5, c]
	return best

## Aehnlichkeit in Stuecken von einer Sekunde, jedes darf ein wenig wandern (der Puffer waechst und schrumpft in den Pausen): Mittelwert
static func gleich(a: PackedFloat32Array, b: PackedFloat32Array, v: int) -> float:
	var s := 0.0; var n := 0
	for i in range(0, a.size() - 16000, 16000):
		var x := a.slice(i, i + 16000); if db(x) < -45.0: continue
		s += versatz(x, b.slice(i + maxi(0, v - 80) * 16, i + (v + 180) * 16 + 16000), 200)[1]; n += 1
	return s / maxi(1, n)
## Kein Mikrofon, abgezogen, nur Stille, aus, stumm, Hoerweite, alte Tastenbelegung
class Runde extends Node:
	signal player_left(nr: int); signal geaendert
	var online := true; var ich := 1; var players := {1: {name = "Max", knoten = null}, 2: {name = "Mia", knoten = null}}; var _leitung: RefCounted = null
	func name_von(nr: int) -> String: return players[nr].name
func _bis(tu: Callable, sek: float) -> bool:
	var t := Time.get_ticks_msec(); while not tu.call() and Time.get_ticks_msec() - t < sek * 1000.0: await process_frame
	return tu.call()
func _geraet() -> void:
	print("--- geraet"); var g: Node = root.get_node("Game"); g.fluechtig = true; g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; Engine.max_fps = 60; var E: GDScript = load("res://scripts/core/input_setup.gd"); E.setup()
	var gesagt := []; root.get_node("Events").toast.connect(func(a: String, _b: String, _c: String) -> void: gesagt.append(a))
	var r := Runde.new(); root.add_child(r); var st: Node = load("res://scripts/net/stimme.gd").new(); st.net = r; r.add_child(st); var t0 := Time.get_ticks_msec(); var rufe := [0]; var art := ["ton"]
	pruefe(not g.settings.stimme_an, "ab Werk ist das Mikrofon aus"); for i in 30: await process_frame
	pruefe(not st.offen() and st.fehler == "", "aus: nichts geoeffnet"); Input.action_press("sprechen"); for i in 5: await process_frame
	Input.action_release("sprechen"); pruefe(not st.offen() and gesagt == ["Dein Mikrofon ist aus"], "Taste ohne Mikrofon: ein Satz, sonst nichts %s" % str(gesagt)); gesagt.clear()
	t0 = Time.get_ticks_msec(); g.settings.stimme_an = true; st.geraete(); await _bis(func() -> bool: return st.fehler != "", 7.0); print("  hier ohne Mikrofon: %s (nach %d ms)" % [st.fehler, Time.get_ticks_msec() - t0])
	pruefe(st.fehler in [st.F_AUF, st.F_WEG] and not st.offen() and gesagt == ["Dein Mikrofon geht nicht"], "kein Mikrofon: ein freundlicher Satz, genau einmal %s" % str(gesagt)); gesagt.clear()
	# Attrappe: erst Ton, dann abgezogen, dann wieder da, dann nur Stille
	var y := mikro(silben(6.0), 48000); var pos := [0]; var uh := [Time.get_ticks_usec()]
	st.attrappe = func() -> PackedVector2Array:
		rufe[0] += 1; var n := int((Time.get_ticks_usec() - uh[0]) * .048); uh[0] = Time.get_ticks_usec(); if art[0] == "weg" or n <= 0: return PackedVector2Array()
		var z := PackedVector2Array(); z.resize(mini(n, 9600)); if art[0] == "still": z.resize(9600); return z
		for i in z.size(): z[i] = y[(pos[0] + i) % y.size()]
		pos[0] += z.size(); return z
	st.neu_oeffnen(); g.settings.stimme_art = "offen"; await _bis(func() -> bool: return st.ich_rede(), 5.0); pruefe(st.offen() and st.ich_rede() and st.redet(1) > 0.0 and st.fehler == "", "Mikrofon da: man hoert mich")
	g.settings.stimme_art = "druecken"; await _bis(func() -> bool: return not st.ich_rede(), 3.0); pruefe(not st.ich_rede() and st.pegel() > 0.0, "Taste halten: ohne Taste still, Pegel laeuft"); Input.action_press("sprechen"); await _bis(func() -> bool: return st.ich_rede(), 4.0); pruefe(st.ich_rede(), "mit Taste hoert man mich"); Input.action_release("sprechen")
	var feld := LineEdit.new(); root.add_child(feld); feld.grab_focus(); Input.action_press("sprechen"); for i in 5: await process_frame
	pruefe(not st.f.taste, "wer schreibt, spricht nicht"); Input.action_release("sprechen"); feld.free()
	r.online = false; for i in 20: await process_frame
	pruefe(not st.offen() and not st.f.laeuft(), "Runde zu Ende: Mikrofon zu, Faden aus"); st.pruefen = true; await _bis(func() -> bool: return st.pegel() > 0.0, 3.0); pruefe(st.offen(), "Einstellungen pruefen den Pegel auch ohne Runde")
	st.probe_an(); await _bis(func() -> bool: return st.probe_stand() == 2.0, 6.0); pruefe(st.probe_stand() == 2.0, "Hoerprobe: aufgenommen, spielt ab"); await _bis(func() -> bool: return st.probe_stand() < 0.0, 8.0); pruefe(st.probe_stand() < 0.0, "Hoerprobe: fertig"); st.pruefen = false; r.online = true
	await _bis(func() -> bool: return st.offen(), 2.0); art[0] = "weg"; t0 = Time.get_ticks_msec(); await _bis(func() -> bool: return st.fehler != "", 9.0); pruefe(st.fehler == st.F_WEG and not st.offen() and gesagt == ["Dein Mikrofon geht nicht"], "abgezogen: Satz nach %d ms" % (Time.get_ticks_msec() - t0)); gesagt.clear()
	art[0] = "ton"; Input.action_press("sprechen"); await _bis(func() -> bool: return st.ich_rede(), 4.0); Input.action_release("sprechen"); pruefe(st.fehler == "" and st.offen(), "wieder angesteckt: Taste druecken genuegt")
	art[0] = "still"; t0 = Time.get_ticks_msec(); await _bis(func() -> bool: return st.fehler != "", 24.0); pruefe(st.fehler == st.F_STILL, "nur Stille (gesperrt oder stumm): Satz nach %d ms" % (Time.get_ticks_msec() - t0))
	st.setze_stumm(2, true); pruefe(st.stumm(2) and st._l[2].s.stumm, "Mia stumm"); st._weg(2); for i in 3: await process_frame
	pruefe(st._l[2].s.stumm, "bleibt stumm, wenn sie wiederkommt"); st.setze_stumm(2, false); pruefe(not st.stumm(2), "wieder zu hoeren")
	var ho := func(m: float) -> int: return st.hoerer({1: Vector3.ZERO, 2: Vector3(m, 0, 0)}, {77: 2}, 1)[1].size()
	pruefe([ho.call(60), ho.call(47), ho.call(44), ho.call(47), ho.call(51), ho.call(47)] == [0, 0, 1, 1, 0, 0], "Hoerweite 45 m hinein, 50 m hinaus")
	for q: Array in [[{}, null], [{keys = {}}, null], [{keys = {radio = ["key:Z"]}}, ["key:O"]], [{keys = {gas = ["key:Up"]}}, null], [{keys = {radio = ["key:Z"], sprechen = ["key:K"]}}, ["key:K"]]]: var s: Dictionary = q[0].duplicate(true); E.umzug_sprechen(s); pruefe((s.get("keys", {}) as Dictionary).get("sprechen") == q[1], "alte Tasten %s -> %s, soll %s" % [q[0], (s.get("keys", {}) as Dictionary).get("sprechen"), q[1]])
	for q: Array in [[{keys = {}}, null], [{keys = {gas = ["key:Up"]}}, null], [{keys = {licht = ["key:U"]}}, ["key:O"]], [{keys = {licht = ["key:U"], radio = ["key:Z"]}}, ["key:O"]]]: var s: Dictionary = q[0].duplicate(true); E.umzug_absteigen(s); E.umzug_sprechen(s); var k: Dictionary = s.get("keys", {}); pruefe(k.get("absteigen") == q[1] and (not k.has("sprechen") or k.get("sprechen") != k.get("absteigen")), "Absteigen %s -> %s, soll %s" % [q[0], k, q[1]])
	t0 = Time.get_ticks_msec(); r.free(); pruefe(Time.get_ticks_msec() - t0 < 100, "Schluss nach %d ms" % (Time.get_ticks_msec() - t0)); print("stimme: ", "ALLES GUT" if fehler == 0 else "%d FEHLER" % fehler); quit(1 if fehler else 0)

## Ein ganzer Weg: alle reden durcheinander, Spieler 1 ist Gastgeber. Heraus kommt je Hoerer und Sprecher ein Abspieler
func lauf(reden: Array, leute: int, verzug: float, zittern: float, verlust: float, rate: int, dauernd := true) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = 11; var fd: Array = []; var ab := {}; var netz: Array = []; var dort: Array = []; var zeit := [0.0]; var bytes := [0, 0]; var ende := 0.0
	for i in leute: dort.append([])
	var weg := func(von: int, zu: int, b: PackedByteArray) -> void:                                   # eine Strecke
		bytes[0] += b.size(); bytes[1] += 1
		if rng.randf() * 100.0 < verlust: return
		netz.append([zeit[0] + verzug * .5 + absf(rng.randfn(0.0, zittern * .5)), von, zu, b.duplicate()])
	for i in leute:
		var f := F.new(); f.rate = rate; f.offen = true; f.darf = true; f.dauernd = dauernd; var y := mikro(reden[i % reden.size()], rate); var p := [0]; ende = maxf(ende, y.size() * 1000.0 / rate)
		f.quelle = func() -> PackedVector2Array: var bis := mini(y.size(), int(zeit[0] * rate / 1000.0) / 480 * 480); var r := y.slice(p[0], bis); p[0] = bis; return r
		f.gib = func(b: PackedByteArray) -> void:
			b[1] = i + 1; if i > 0: weg.call(i, 0, b); return
			for q in range(1, leute): weg.call(0, q, b)
		f.hole = func() -> Array: var l: Array = dort[i]; dort[i] = []; return l
		for q in leute:
			if q != i: var s := f.neu(q + 1); var a := Abspieler.new(); s.pb = a; s.platz = a.get_frames_available(); ab[[i, q]] = a
		fd.append(f)
	var t := 0.0; var us := 0; var laengst := 0
	while t < ende + 700.0:
		zeit[0] = t; var da := netz.filter(func(x: Array) -> bool: return x[0] <= t); netz.assign(netz.filter(func(x: Array) -> bool: return x[0] > t))
		for x: Array in da:
			if x[2] == 0:
				for q in range(1, leute): if q != x[1]: weg.call(x[1], q, x[3])                          # der Gastgeber reicht weiter, nie zurueck an den Absender
			dort[x[2]].append([x[3][1], x[3], t])
		for i in leute:
			var u := Time.get_ticks_usec(); fd[i].takt(t); u = Time.get_ticks_usec() - u; us += u; laengst = maxi(laengst, u)
			for q in leute: if q != i: ab[[i, q]].an = fd[i].sprecher(q + 1).laeuft; ab[[i, q]].spiele(t)
		t += 7.0 + rng.randf() * 2.0
	return {fd = fd, ab = ab, us = us, laengst = laengst, s = t * .001, bytes = bytes[0], pakete = bytes[1]}

func teil_weg() -> void:
	var r := stimmen(); var leute := int(o.leute); var e := lauf(r, leute, float(o.verzug), float(o.zittern), float(o.verlust), int(o.rate)); var z := {}
	print("  %d Leute, %s ms Verzug je Weg ueber den Gastgeber halb/halb, Zittern %s ms, Verlust %s %% je Strecke" % [leute, o.verzug, o.zittern, o.verlust])
	for k: Array in e.ab:
		var a: Abspieler = e.ab[k]; var s: RefCounted = e.fd[k[0]].sprecher(k[1] + 1); if leute > 3 and k[0] > 2: continue
		var v := versatz(r[k[1] % r.size()], a.aus); var gl := gleich(r[k[1] % r.size()], a.aus, int(v[0])); var rein := float(o.verzug) * (.5 if k[0] == 0 or k[1] == 0 else 1.0)
		print("  Hoerer %d hoert %d: %.0f ms spaeter (davon Netz %.0f), Aehnlichkeit %.2f (stueckweise %.2f), leer gelaufen %.0f ms, Ziel %.0f ms, %s" % [k[0] + 1, k[1] + 1, v[0], rein, v[1], gl, a.leer / 16.0, s.ziel, str(s.zahl).replace("\"", "")])
		if v[0] - rein > 280 or gl < .88: fehler += 1; print("  FEHLER  zu spaet oder nicht zu verstehen")
		if o.aus != "": schreib("%s/h%d_s%d.wav" % [o.aus, k[0] + 1, k[1] + 1], a.aus)
	print("  Rechenzeit je Spieler %.1f ms je Sekunde = %.2f ms je Bild bei 60 Bildern, laengster Durchgang %.1f ms (im eigenen Faden)" % [e.us * .001 / e.s / leute, e.us * .001 / e.s / leute / 60.0, e.laengst * .001])
	print("  Daten: %.1f kbit/s je Strecke, solange alle reden (%.0f Pakete/s, im Mittel %d Byte)" % [e.bytes * 8.0 / 1000.0 / e.s / (leute - 1) / leute, e.pakete / e.s / (leute - 1) / leute, e.bytes / maxi(1, e.pakete)])
func teil_pult() -> void:
	for ra: int in [16000, 44100, 48000, 96000]:                                                       # Ton 1 kHz muss durch, 9,5 kHz (waere sonst als 6,5 kHz zu hoeren) nicht
		var w := F.Wandler.new(ra); var p := [0.0, 0.0]
		for q in 2:
			var f: float = [1000.0, 9500.0][q]; var x := PackedVector2Array()
			for i in ra / 2: var v := .5 * sin(TAU * f * i / ra); x.append(Vector2(v, v))
			w = F.Wandler.new(ra); var y := PackedFloat32Array(); var u := Time.get_ticks_usec()
			for i in range(0, x.size(), ra / 100): y.append_array(w.wandle(x.slice(i, i + ra / 100)))
			if q == 0: print("  %d Hz: %d Werte aus einer halben Sekunde, %.1f ms je Sekunde" % [ra, y.size(), (Time.get_ticks_usec() - u) * .002])
			p[q] = db(y, 1000, 7000) + 9.03
		pruefe(absf(p[0]) < .5 and (p[1] < -30.0 or ra == 16000), "Wandler %d: 1 kHz %.1f dB, 9,5 kHz %.1f dB" % [ra, p[0], p[1]])
	for la: float in [.05, .3, 1.0, 2.5]:
		var pu := F.Pult.new(); var x := silben(6.0, 120.0, 3); var y := PackedFloat32Array(); var auf := 0; var rng := RandomNumberGenerator.new()
		for i in x.size(): x[i] = clampf(x[i] * la + rng.randf_range(-.0006, .0006), -1.0, 1.0)
		for i in range(0, x.size() - 511, 512): y.append_array(pu.block(x.slice(i, i + 512))); auf += int(pu.offen)
		var sp := 0.0
		for v in y: sp = maxf(sp, absf(v))
		pruefe(sp <= .995 and auf > 80, "Pegel rein %.0f dB -> raus %.0f dB, Spitze %.2f, Tor offen %d von 187 Bloecken, Boden %.0f dB" % [db(x), db(y, 32000), sp, auf, pu.boden])
	var pu2 := F.Pult.new(); var rng2 := RandomNumberGenerator.new(); var auf2 := 0
	for i in 200:
		var x := PackedFloat32Array()
		for k in 512: x.append(rng2.randf_range(-.02, .02) + (.4 * exp(-k * .05) if i % 40 == 9 else 0.0))
		pu2.block(x); if i > 20: auf2 += int(pu2.offen)
	pruefe(auf2 == 0, "nur Rauschen (Luefter) und Tastenklicks: Tor bleibt zu (%d)" % auf2)
## Kaputte und boesartige Pakete: kein Fehler, kein Haenger, Klang bleibt in den Grenzen
func teil_muell() -> void:
	var s := F.Sprecher.new(); var a := Abspieler.new(); s.pb = a; s.platz = a.get_frames_available(); var rng := RandomNumberGenerator.new(); rng.seed = 4; var t := 0.0; var u := Time.get_ticks_usec(); var lang := 0
	for i in 6000:
		var b := PackedByteArray()
		for k in rng.randi_range(0, 230): b.append(rng.randi() & 255)
		if b.size() > 6: b[0] = 4; if rng.randf() < .8: b[2] = i & 255; b[3] = i >> 8; b[4] = 0; b[5] = mini(b[5], b.size() - 6)
		var q := Time.get_ticks_usec(); s.rein(b, t); s.takt(t); a.spiele(t); lang = maxi(lang, Time.get_ticks_usec() - q); t += 32.0 * rng.randf() * 2.0
	var m := 0.0
	for v in a.aus: m = maxf(m, absf(v) if is_finite(v) else 99.0)
	pruefe(m <= 1.0 and s._p.size() < 40, "6000 Muellpakete: Spitze %.2f, laengster Durchgang %.1f ms, %d ms gesamt, Vorrat %d" % [m, lang * .001, (Time.get_ticks_usec() - u) / 1000, s._p.size()])

# ------------------------------------------------------------------ mit echten Prozessen
## Schlechte Strecke auf diesem Rechner: haelt jedes Datagramm fest, wuerfelt Verlust und Zittern
class Strecke:
	var a := PacketPeerUDP.new(); var b := PacketPeerUDP.new(); var th := Thread.new(); var aus := false; var ms := 75.0; var zit := 12.0; var verl := 5.0; var _l: Array = []; var gast := 0
	func los(tor: int, ziel: int) -> bool:
		if a.bind(tor, "127.0.0.1") != OK or b.bind(0, "127.0.0.1") != OK: return false
		b.set_dest_address("127.0.0.1", ziel); return th.start(_lauf) == OK
	func _lauf() -> void:
		var r := RandomNumberGenerator.new(); r.seed = 9
		while not aus:
			var t := Time.get_ticks_usec() * .001
			while a.get_available_packet_count() > 0:
				var p := a.get_packet(); gast = a.get_packet_port(); if r.randf() * 100.0 >= verl: _l.append([t + ms + absf(r.randfn(0.0, zit)), true, p])
			while b.get_available_packet_count() > 0: var p := b.get_packet(); if r.randf() * 100.0 >= verl: _l.append([t + ms + absf(r.randfn(0.0, zit)), false, p])
			for x: Array in _l:
				if x[0] > t: continue
				if x[1]: b.put_packet(x[2])
				elif gast: a.set_dest_address("127.0.0.1", gast); a.put_packet(x[2])
			_l = _l.filter(func(x: Array) -> bool: return x[0] > t); OS.delay_usec(700)
class Puppe extends Node3D:
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); var remote := false
	func teleport(q: Vector3, _y: float) -> void: global_position = q
	func set_input_enabled(_b: bool) -> void: pass
static func uhr() -> float: return Time.get_unix_time_from_system()
func _warte(bis: float) -> void: while uhr() < bis: await process_frame
func _netz() -> void:
	var g: Node = root.get_node("Game"); g.fluechtig = true; g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; Engine.max_fps = 60; var leute := int(o.leute); var platz := int(o.rolle) if o.rolle != "" else 0
	g.settings.name = "Max" if platz == 0 else "Fahrer%d" % platz; g.settings.stimme_an = true; g.settings.stimme_art = "offen"; var ordner := str(o.ordner) if o.ordner != "" else str(o.aus); DirAccess.make_dir_recursive_absolute(ordner)
	var p := Puppe.new(); root.add_child(p); g.player = p; var n: Node = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.treff_an = false; root.add_child(n); var kam := Camera3D.new(); root.add_child(kam); kam.make_current()
	var fern := leute >= 3 and platz == leute - 1; var ort := Vector3(sin(TAU * platz / leute), 0, -cos(TAU * platz / leute)) * 5.0; var orte := [ort + Vector3(140, 0, 0) if fern else ort]
	physics_frame.connect(func() -> void: p.st.transform = Transform3D(Basis(), orte[0]); p.global_position = orte[0]; kam.global_position = orte[0] + Vector3(0, 1.6, .5))
	var st: Node = n.stimme; var y := mikro(stimmen()[platz % stimmen().size()] if o.wav != "" else silben(9.0, 105.0 + 17.0 * platz, platz + 1), 48000); var t0 := [float(o.t0)]; var pos := [0]
	st.attrappe = func() -> PackedVector2Array: 
		var bis := int((uhr() - t0[0]) * 48000.0) if t0[0] > 0.0 else -1
		if bis < 0 or pos[0] >= y.size(): var z := PackedVector2Array(); z.resize(480); z.fill(Vector2(.0002, .0002)); return z          # ein Mikrofon liefert immer etwas, auch wenn keiner redet
		bis = mini(bis, y.size()); var r := y.slice(pos[0], bis); pos[0] = bis; return r
	var kinder := []; var strecken := []; var port := int(o.port); var gut := false
	if platz == 0:
		gut = await n.host(port); t0[0] = uhr() + 9.0 + leute * 1.5
		for i in range(1, leute):
			var s := Strecke.new(); s.ms = float(o.verzug) * .5; s.zit = float(o.zittern) * .5; s.verl = float(o.verlust); if not s.los(port + i, port): print("Tor belegt"); quit(1); return
			strecken.append(s); kinder.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", ".", "--script", "res://dev/test_stimme.gd", "--", "teil=netz", "rolle=%d" % i, "leute=%d" % leute, "port=%d" % port, "t0=%.3f" % t0[0], "ordner=" + ordner, "wav=" + str(o.wav)]))
	else: gut = await n.join("127.0.0.1:%d" % (port + platz))
	if not gut: print("%d kommt nicht hinein: %s" % [platz, n.status]); quit(1); return
	var bus := AudioServer.get_bus_index("Reden"); var fang := AudioEffectCapture.new(); fang.buffer_length = 2.0; AudioServer.add_bus_effect(bus, fang); var ton := PackedVector2Array(); var a0 := -1.0
	st.set_process(false); var us := 0; var bilder := 0; var lmax := 0; var zaehl := {}; var stand := func(m: String) -> void: zaehl[m] = {}; for nr: int in st._l: zaehl[m][nr] = st._l[nr].s.zahl.pakete
	var schritt := 0; var letzt := uhr(); var last0 := 0.0; var bytes0 := 0; var mitleser := {}; var rl := 0.0
	while uhr() < t0[0] + 14.5:
		await process_frame; var jetzt := uhr(); var u := Time.get_ticks_usec(); st._process(jetzt - letzt); u = Time.get_ticks_usec() - u; letzt = jetzt
		if schritt >= 1: us += u; bilder += 1; lmax = maxi(lmax, u)
		var k := fang.get_frames_available(); if k > 0: ton.append_array(fang.get_buffer(k)) if a0 >= 0.0 else fang.clear_buffer(); if a0 < 0.0 and jetzt > t0[0]: a0 = uhr()
		for nr: int in st._l: if st.redet(nr) > 0.0: mitleser[nr] = mitleser.get(nr, 0) + 1
		if schritt == 0 and jetzt > t0[0]: schritt = 1; stand.call("anfang"); last0 = st.f.last; st.f.last_max = 0.0; bytes0 = n._leitung.bytes if n._leitung else 0
		if schritt == 1 and jetzt > t0[0] + 6.0: schritt = 2; stand.call("mitte"); orte[0] = ort
		if n._leitung and n._leitung.rede_rate > rl: rl = n._leitung.rede_rate
		if schritt == 2 and jetzt > t0[0] + 9.6: schritt = 3; stand.call("nah"); zaehl.zahl = {}; for nr: int in st._l: zaehl.zahl[nr] = st._l[nr].s.zahl.duplicate()
		if schritt == 3 and platz == 0 and g.regel("sprechen"): g.setze_regel("sprechen", false)
		if schritt == 3 and jetzt > t0[0] + 11.0: schritt = 4; stand.call("aus1")
		if schritt == 4 and jetzt > t0[0] + 13.0: schritt = 5; stand.call("aus2")
	var erg := {platz = platz, ich = n.ich, leute = n.players.size(), bild_us = float(us) / maxi(1, bilder), bild_max = lmax, faden_ms_s = (st.f.last - last0) * .001 / 13.5, faden_max = st.f.last_max, zahl = {}, zaehl = zaehl, fehler = st.fehler, regel = g.regel("sprechen"), rede_rate = rl, redet = mitleser}
	for nr: int in st._l: erg.zahl[nr] = st._l[nr].s.zahl
	var x := PackedFloat32Array(); x.resize(ton.size()); for i in ton.size(): x[i] = (ton[i].x + ton[i].y) * .5
	var li := 0.0; var re := 0.0
	for v in ton: li += v.x * v.x; re += v.y * v.y
	erg.links_db = 10.0 * log(li / maxi(1, ton.size()) + 1e-12) / log(10.0); erg.rechts_db = 10.0 * log(re / maxi(1, ton.size()) + 1e-12) / log(10.0); erg.versatz_ms = (a0 - t0[0]) * 1000.0
	var w := AudioStreamWAV.new(); var r2 := PackedByteArray(); r2.resize(x.size() * 2); for i in x.size(): r2.encode_s16(i * 2, clampi(roundi(x[i] * 32767.0), -32768, 32767))
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = int(AudioServer.get_mix_rate()); w.data = r2; w.save_to_wav("%s/netz%d.wav" % [ordner, platz]); var fi := FileAccess.open("%s/netz%d.json" % [ordner, platz], FileAccess.WRITE); fi.store_string(JSON.stringify(erg)); fi.close()
	if platz == 0:
		await _warte(uhr() + 4.0); for s: Strecke in strecken: s.aus = true; s.th.wait_to_finish()
		for k: int in kinder: if OS.is_process_running(k): OS.kill(k)
	var tz := Time.get_ticks_msec(); n.leave(); st.zu(); print("%d: zu nach %d ms" % [platz, Time.get_ticks_msec() - tz]); n.queue_free(); await process_frame; quit(0)
