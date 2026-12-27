extends RefCounted
## DER TONFADEN fuers Sprechen (gehoert zu stimme.gd): holt das Mikrofon ab, macht es klein, verschickt es, und macht aus dem, was ankommt, wieder Klang. Im Hauptfaden kostet Sprechen dadurch fast nichts.
##   los() · halt() · takt(ms) = ein Durchgang (Tests rufen ihn selbst mit gerechneter Uhr) · quelle() -> PackedVector2Array (Mikrofon oder Testsignal) · gib(Bytes) = verschicken · hole() -> [[nr, Bytes, ms], ...]
## Paket: T_STIMME, nr, Zaehler (2 Byte), Schalter, Laenge, Hauptteil, grobe Kopie des vorigen Pakets. Der Zaehler laeuft alle 32 ms weiter, auch wenn gerade niemand spricht: So weiss der Empfaenger, wie lange die Pause war.
const Kode := preload("res://scripts/net/stimme_kode.gd")
const Paket := preload("res://scripts/net/paket.gd")
const MS := 32.0                             ## Laenge eines Pakets
const JE := 512
const ANFANG := 1                            ## Schalter: Rede faengt an
const ENDE := 2                              ## Rede ist vorbei (kein Hauptteil)
const KOPF := 6
const GROSS := KOPF + 136 + 64
const VORRAT := 400                          ## so viele Werte (25 ms) liegen mindestens fertig im Abspieler, darunter kommt das naechste Paket dran. Holt der Tontreiber groessere Haeppchen (haps), liegt mehr bereit
const NACH := 7                              ## Taste los: noch so viele Pakete (0,2 s), sonst fehlt die letzte Silbe

## ---------------------------------------------------------------- Mikrofon -> 16 kHz mono
class Wandler:
	var rate := 0; var _auf := 1; var _ab := 3; var _nv := 24; var _t := 48; var _h := PackedVector4Array(); var _rest := PackedFloat32Array(); var _pos := 0
	func _init(r: int) -> void:
		rate = clampi(r, 8000, 192000); var g := rate; var b := 16000
		while b: var c := g % b; g = b; b = c
		_auf = 16000 / g; _ab = rate / g; if _auf > 320: _auf = 320; _ab = roundi(rate / 50.0)
		_nv = maxi(8, ceili(6.0 * rate / 48000.0) * 4); _t = _nv * 2; var fg := minf(rate, 16000.0) * .465 / rate; var m := (_t - 1) * .5
		for p in _auf:                                                                                # je Zwischenstelle ein Satz Filterwerte, links und rechts gleich: macht nebenbei mono
			var w := PackedFloat32Array(); var s := 0.0
			for i in _t:
				var x := i - m - p / float(_auf); var u := clampf(x / (_t * .5), -1.0, 1.0); var f := (.42 + .5 * cos(PI * u) + .08 * cos(TAU * u)) * (2.0 * fg if absf(x) < 1e-6 else sin(TAU * fg * x) / (PI * x)); w.append(f); s += f
			for i in _nv: _h.append(Vector4(w[2 * i], w[2 * i], w[2 * i + 1], w[2 * i + 1]) * (.5 / s))
	func wandle(fr: PackedVector2Array) -> PackedFloat32Array:
		_rest.append_array(fr.to_byte_array().to_float32_array()); var o := PackedFloat32Array(); var n := _rest.size() / 2; if n < _t + 4: return o
		var ge := _rest.slice(0, n / 2 * 4).to_byte_array().to_vector4_array(); var un := _rest.slice(2, 2 + (n - 1) / 2 * 4).to_byte_array().to_vector4_array(); var h := _h; var p := _pos; var gr := n - _t - 1; var nv := _nv
		while true:
			var i := p / _auf; if i > gr: break
			var v := un if i & 1 else ge; var j := i >> 1; var q := (p % _auf) * nv; var s := 0.0
			for k in range(0, nv, 4): s += v[j + k].dot(h[q + k]) + v[j + k + 1].dot(h[q + k + 1]) + v[j + k + 2].dot(h[q + k + 2]) + v[j + k + 3].dot(h[q + k + 3])
			o.append(s); p += _ab
		var weg := mini(p / _auf, n) & ~1; _rest = _rest.slice(weg * 2); _pos = p - weg * _auf; return o

## ---------------------------------------------------------------- Rumpeln weg, Rauschtor, Pegel
class Pult:
	const ZIEL := -18.0                      ## dB: so laut kommt jeder an, ob leise oder laut gesprochen
	var offen := false                       ## da spricht jemand
	var laut := -90.0                        ## dB vor der Regelung (Anzeige)
	var boden := -62.0                       ## Grundrauschen in dB
	var strenger := 0.0                      ## dB: hoehere Schwelle, solange andere aus den Lautsprechern reden
	var plus := 6.0                          ## Verstaerkung in dB
	var _z1 := 0.0; var _z2 := 0.0; var _g := 1.0; var _halt := 0; var _ring := PackedFloat32Array([0, 0, 0, 0, 0]); var _min := 0.0; var _nm := 0; var _st := -30.0; var _ruhe := 0.0
	func block(x: PackedFloat32Array) -> PackedFloat32Array:
		var z1 := _z1; var z2 := _z2; var y := PackedFloat32Array(); y.resize(512); var e := PackedFloat32Array(); var sp := PackedFloat32Array(); var i := 0
		for s in 4:                                                                                   # Hochpass 110 Hz (Wind, Tisch, Brummen), dazu Pegel und Spitze je 8 ms
			var q := 0.0; var m := 0.0
			for _k in 128:
				var a := x[i]; var v := .96991 * a + z1; z1 = -1.93982 * a + 1.93892 * v + z2; z2 = .96991 * a - .94073 * v; y[i] = v; i += 1; q += v * v; if absf(v) > m: m = absf(v)
			e.append(maxf(-90.0, 4.342945 * log(q / 128.0 + 1e-10))); sp.append(m)
		_z1 = z1 if absf(z1) > 1e-15 else 0.0; _z2 = z2 if absf(z2) > 1e-15 else 0.0
		var hoch := 0; laut = -90.0; var ab := maxf(boden + 10.0, -57.0) + strenger
		for s in 4: laut = maxf(laut, e[s]); hoch += int(e[s] > ab); _min = minf(_min, e[s])
		var l := _min; for r in _ring: l = minf(l, r)
		boden = clampf(l + 2.0, -80.0, -28.0); _nm += 1; if _nm >= 16: _nm = 0; _ring.remove_at(0); _ring.append(_min); _min = 0.0          # das Leiseste der letzten 2,5 s
		if hoch >= (1 if _halt > 0 else 2): _halt = 12                                                  # ein einzelner Knacks (Tastatur) macht nicht auf
		elif _halt > 0: _halt -= 1
		offen = _halt > 0; i = 0
		for s in 4:
			if e[s] > ab: _st += (e[s] - _st) * (.18 if e[s] > _st else .012); _st = maxf(_st, -52.0)
			var soll := clampf(ZIEL - _st, -9.0, 26.0); plus = move_toward(plus, soll, .12 if soll > plus else .6); _ruhe = move_toward(_ruhe, 0.0 if offen else -10.0, 2.5 if offen else .5)
			var g := pow(10.0, (plus + _ruhe) * .05); var m := maxf(sp[s], sp[mini(s + 1, 3)]); if m * g > .85: g = .85 / m; plus = minf(plus, 8.685889 * log(g) - _ruhe)
			var d := (g - _g) / 128.0; var gi := _g
			for _k in 128: gi += d; var v := y[i] * gi; y[i] = v if absf(v) < .9 else signf(v) * (.9 + .09 * tanh((absf(v) - .9) * 11.0)); i += 1
			_g = g
		return y

## ---------------------------------------------------------------- einer, der spricht
class Sprecher:
	var nr := 0; var pb: Object = null; var platz := 0          ## pb = AudioStreamGeneratorPlayback (gibt stimme.gd), platz = freie Werte, wenn er leer ist
	var stumm := false; var pegel := 0.0; var zuletzt := -99999.0          ## zuletzt = ms: wann das letzte Mal etwas zu hoeren war
	var wand := 0.0; var helm := 0.0         ## 0..1, setzt der Hauptfaden: Wand dazwischen, ich trage selbst den Helm
	static var haps := 260.0                 ## so viele Werte holt der Tontreiber auf einmal (gemessen, fuer alle gleich)
	var _da := 0; var laeuft := false; var ziel := 60.0; var jit := 26.0; var dmin := INF; var zahl := {pakete = 0, spaet = 0, kopie = 0, luecke = 0, warten = 0, kuerzer = 0, stau = 0, halt = 0}
	var _n := Kode.Nehmer.new(); var _p := {}; var _g := {}; var _naechst := 0; var _letzt := -1; var _ende := -1; var _gew := PackedFloat32Array(); var _wi := -1.0; var _hi := -1.0; var _lang := 0
	## Wie viel von jeder Tonhoehe ankommt: sein Helm nimmt oben etwas weg, meiner mehr, eine Wand fast alles ueber 800 Hz. Wechselt in kleinen Schritten, sonst hoert man es
	func _gewichte() -> void:
		var w := move_toward(_wi, wand, .2) if _wi >= 0.0 else wand; var h := move_toward(_hi, helm, .2) if _hi >= 0.0 else helm; if w == _wi and h == _hi: return
		_wi = w; _hi = h; var fg := 7600.0 * pow(.105, w); var l := pow(10.0, -6.0 * w * .05); if _gew.size() != 256: _gew.resize(256)
		for k in 256:
			var f := (k + .5) * 31.25; var r := f / fg; r *= r; var o := log(maxf(f, 320.0) / 320.0) / log(25.0)          # o = 0 bei 320 Hz, 1 bei 8 kHz
			_gew[k] = l / sqrt(1.0 + r * r) * pow(10.0, (-3.5 * o + h * (1.5 - 11.0 * o)) * .05)          # -3,5 dB oben: Er spricht ja selbst durch einen Helm
	func rein(b: PackedByteArray, t: float) -> void:
		var n := b.size(); if n < KOPF or n > GROSS or stumm: return
		var lh := b[5]; if KOPF + lh > n: return
		var z := b[2] | b[3] << 8; var s := z if _letzt < 0 else _letzt + ((z - _letzt + 32768) & 0xffff) - 32768
		if _letzt < 0 or absi(s - _letzt) > 1500 or s < 0: s = z + 65536; _leer(); dmin = INF
		if laeuft and s < _naechst: zahl.spaet += 1; return
		if _p.has(s) or _ende == s: return
		_letzt = maxi(_letzt, s); zahl.pakete += 1; var d := t - s * MS
		if d < dmin or not laeuft and d - dmin > 250.0 + jit: dmin = d
		else:
			dmin += .03; var u := minf(d - dmin, 220.0)
			if not b[4] & (ANFANG | ENDE): jit = u if u > jit else maxf(4.0, jit - .02 - (jit - u) * .002)
		ziel = clampf(jit * 1.05 + 44.0, 52.0, 140.0)                                                # 44 = ein Paket weiter schauen (dort steckt die Kopie) und etwas Luft; dazu kommen 25 ms im Abspieler
		if lh > 0: _p[s] = b.slice(KOPF, KOPF + lh)
		if n > KOPF + lh and not (laeuft and s - 1 < _naechst): _g[s - 1] = b.slice(KOPF + lh)
		if b[4] & ENDE: _ende = s
	func _leer() -> void: _p.clear(); _g.clear(); _ende = -1; laeuft = false; _n.neu(); _lang = 0; pegel = 0.0
	func takt(t: float) -> void:
		if stumm: if laeuft or _p.size(): _leer()
		if pb == null: if _p.size() > 25: _leer()
		if pb == null or stumm: return
		if not laeuft:
			if _p.is_empty(): _g.clear(); _ende = -1; return
			var s: int = _p.keys().min(); if t < dmin + s * MS + ziel: return
			laeuft = true; _naechst = s; _n.neu(); _lang = 0; _da = 0
		var da: int = platz - pb.get_frames_available(); haps = maxf(haps - .05, minf(1700.0, _da - da))
		if da <= 0 and _da > 0: zahl.halt += 1; haps = minf(1700.0, haps + 100.0)                     # leer gelaufen: beim naechsten Mal mehr bereitlegen
		var vor := maxi(VORRAT, int(haps) + 140)
		while laeuft and da < vor:
			var x := _einer(t); if _n.fehlt == 0: zuletzt = t
			if laeuft and _n.fehlt == 0:                                                              # zu weit hinten? Eine Schwingung herausnehmen, das hoert man nicht
				var zu := t - (dmin + _naechst * MS) - ziel; _lang = _lang + 1 if zu > 20.0 else 0
				if zu > 90.0 or _lang > 20: x = _kuerzer(x, minf(zu, 28.0))
			var q := 0.0; var f := PackedVector2Array(); var m := x.size(); f.resize(m)
			for i in m: var v := minf(1.0, maxf(-1.0, x[i])); f[i] = Vector2(v, v); q += v * v
			pegel = lerpf(pegel, sqrt(q / maxi(1, m)), .5); pb.push_buffer(f); da += m
		_da = da
	func _einer(_t: float) -> PackedFloat32Array:
		_gewichte(); var s := _naechst; var x: PackedFloat32Array
		if _p.size() > 9:                                                                             # Stau (das Netz hing): nicht alles nachholen, sondern dorthin springen, wo er gerade ist
			zahl.stau += 1; var neu: int = _p.keys().max() - 2; for k: int in _p.keys(): if k < neu: _p.erase(k)
			_g.clear(); _naechst = _p.keys().min(); return _n.luecke()
		if _p.size() and int(_p.keys().min()) > s + 6: x = _n.rest(); laeuft = false; return x        # das Ende seiner Rede ging verloren, eine neue hat begonnen
		if _p.has(s): x = _n.lies(_p[s], _gew); _p.erase(s)
		elif _ende >= 0 and s >= _ende: x = _n.rest(); laeuft = false; _ende = -1; pegel = 0.0; _g.clear(); return x
		elif _g.has(s): x = _n.lies(_g[s], _gew); zahl.kopie += 1
		elif _p.size() or _ende > s: x = _n.luecke(); zahl.luecke += 1
		else:                                                                                         # nichts da: kurz ueberbruecken und warten, nach 160 ms Schluss
			x = _n.luecke(); zahl.warten += 1; if _n.fehlt >= 5: _leer()
			return x
		_g.erase(s); _naechst = s + 1; return x
	func _kuerzer(x: PackedFloat32Array, ms: float) -> PackedFloat32Array:
		var p := Kode.Nehmer.tonhoehe(_n.hist); var weg := int(ms * 16.0 / p) * p; if weg <= 0 or weg > 384: return x
		var c := 512 - weg; var u := mini(c, 128); var o := x.slice(0, c); for i in u: var a := (i + .5) / u; o[c - u + i] = x[c - u + i] * (1.0 - a) + x[512 - u + i] * a
		zahl.kuerzer += 1; _lang = 0; return o

## ---------------------------------------------------------------- der Faden
var quelle := Callable(); var gib := Callable(); var hole := Callable()
var rate := 48000                            ## Takt des Mikrofons
var offen := false                           ## Mikrofon laeuft (setzt stimme.gd)
var darf := false                            ## verschicken erlaubt
var taste := false; var dauernd := false     ## Taste gedrueckt / immer offen
var probe := 0                               ## 1 = Probe nimmt gerade auf, 2 = fertig, Klang liegt in probe_ton
var probe_ton := PackedFloat32Array(); var probe_teil := 0.0
var pegel := 0.0; var spricht := false       ## 0..1 fuer die Anzeige / geht gerade etwas hinaus
var kam := 0; var ton_ms := 0.0; var still_ms := 0.0       ## seit wann kommt gar nichts / nur digitale Null aus dem Geraet
var andere := false                          ## gerade redet jemand aus den Lautsprechern
var last := 0.0; var last_max := 0.0; var n_takt := 0          ## Rechenzeit in us: Summe, laengster Durchgang (Messwert)
var pult := Pult.new(); var geber := Kode.Geber.new()
var _w: Wandler; var _sam := PackedFloat32Array(); var _zahl := randi() % 60000; var _vor1 := PackedFloat32Array(); var _vor2 := PackedFloat32Array(); var _kopie := PackedByteArray(); var _nach := 0; var _pl: Array = []
var _m := Mutex.new(); var _spr := {}; var _th: Thread; var _aus := false; var _t_alt := -1.0

func los() -> void:
	if _th: return
	Kode.vorbereiten(); _aus = false; _th = Thread.new(); if _th.start(_lauf, Thread.PRIORITY_HIGH) != OK: _th = null
func laeuft() -> bool: return _th != null
func halt() -> void:
	_aus = true; if _th: _th.wait_to_finish(); _th = null
	_schluss_rede()
func _lauf() -> void:
	while not _aus:
		var t := Time.get_ticks_usec(); takt(t * .001); var d := Time.get_ticks_usec() - t; last += d; last_max = maxf(last_max, d); n_takt += 1; OS.delay_usec(clampi(6000 - d, 1000, 6000))
## Sprecher anlegen und wegnehmen (Hauptfaden)
func sprecher(nr: int) -> Sprecher: _m.lock(); var s: Sprecher = _spr.get(nr); _m.unlock(); return s
func neu(nr: int) -> Sprecher: _m.lock(); var s := Sprecher.new(); s.nr = nr; _spr[nr] = s; _m.unlock(); return s
func weg(nr: int) -> void: _m.lock(); _spr.erase(nr); _m.unlock()
func setze_pb(s: Sprecher, pb: Object, platz: int) -> void: _m.lock(); s.pb = pb; s.platz = platz; _m.unlock()
func mikro(an: bool, r := 48000) -> void: _m.lock(); offen = an; rate = r; _w = null; _sam.clear(); kam = 0; ton_ms = 0.0; still_ms = 0.0; pegel = 0.0; _m.unlock()

func takt(t: float) -> void:
	var dt := t - _t_alt if _t_alt >= 0.0 else 6.0; _t_alt = t
	_m.lock()
	if hole.is_valid(): for x: Array in hole.call(): var s: Sprecher = _spr.get(x[0]); if s: s.rein(x[1], x[2])
	if offen: _aufnehmen(dt)
	elif spricht: _schluss_rede()
	for s: Sprecher in _spr.values(): s.takt(t)
	_m.unlock()
func _aufnehmen(dt: float) -> void:
	var fr: PackedVector2Array = quelle.call() if quelle.is_valid() else PackedVector2Array(); if fr.is_empty(): ton_ms += dt; return
	ton_ms = 0.0; var n := fr.size(); kam += n; if fr[0] == Vector2.ZERO and fr[n / 2] == Vector2.ZERO and fr[n - 1] == Vector2.ZERO: still_ms += dt
	else: still_ms = 0.0
	if _w == null: _w = Wandler.new(rate)
	_sam.append_array(_w.wandle(fr)); if _sam.size() > 16000: _sam = _sam.slice(_sam.size() - JE)          # hing: Altes weg, nichts nachreichen
	while _sam.size() >= JE: var x := _sam.slice(0, JE); _sam = _sam.slice(JE); _block(x)
func _block(x: PackedFloat32Array) -> void:
	_zahl = (_zahl + 1) & 0xffff; pult.strenger = 9.0 if andere and dauernd else 0.0; var y := pult.block(x)
	var p := clampf((pult.laut + 60.0) / 50.0, 0.0, 1.0); pegel = p if p > pegel else maxf(p, pegel - .06)
	if probe == 1: _probe(y); _vor2 = _vor1; _vor1 = y; return
	if taste: _nach = NACH
	var will := darf and (pult.offen if dauernd else _nach > 0)
	if will:
		if not spricht:
			spricht = true; _kopie = PackedByteArray(); geber.neu()
			if dauernd and _vor1.size(): geber.anlauf(_vor2); _sende(_zahl - 1, geber.packe(_vor1), ANFANG); _sende(_zahl, geber.packe(y), 0)          # das Tor geht erst auf, wenn man schon redet: das Stueck davor hinterher
			else: geber.anlauf(_vor1); _sende(_zahl, geber.packe(y), ANFANG)
		else: _sende(_zahl, geber.packe(y), 0)
	elif spricht: _schluss_rede()
	if not taste: _nach = maxi(0, _nach - 1)
	_vor2 = _vor1; _vor1 = y
func _sende(z: int, r: Array[PackedByteArray], sch: int) -> void:
	var b := PackedByteArray([Paket.T_STIMME, 0, z & 0xff, (z >> 8) & 0xff, sch, r[0].size()]); b.append_array(r[0]); b.append_array(_kopie); _kopie = r[1]; if gib.is_valid(): gib.call(b)
func _schluss_rede() -> void:
	if not spricht: return
	spricht = false; var b := PackedByteArray([Paket.T_STIMME, 0, _zahl & 0xff, (_zahl >> 8) & 0xff, ENDE, 0]); b.append_array(_kopie); _kopie = PackedByteArray(); _nach = 0
	if gib.is_valid(): gib.call(b); gib.call(b)                                                       # doppelt: geht das letzte verloren, klingt der Schluss sonst abgerissen
## Drei Sekunden aufnehmen und genau so zurueckgeben, wie die anderen es hoeren. Bleibt im Speicher, geht nicht ins Netz
func _probe(y: PackedFloat32Array) -> void:
	if _pl.is_empty(): geber.neu()
	_pl.append(geber.packe(y)[0]); probe_teil = _pl.size() / 94.0; if _pl.size() < 94: return
	var n := Kode.Nehmer.new(); var g := PackedFloat32Array(); g.resize(256); g.fill(1.0); var o := PackedFloat32Array(); for b: PackedByteArray in _pl: o.append_array(n.lies(b, g))
	_pl.clear(); probe_ton = o; probe = 2
func probe_ab() -> void: _m.lock(); _pl.clear(); probe_ton.clear(); probe_teil = 0.0; probe = 1; _m.unlock()
func probe_aus() -> void: _m.lock(); _pl.clear(); probe_ton.clear(); probe = 0; _m.unlock()
