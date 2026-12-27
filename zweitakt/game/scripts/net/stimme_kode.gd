extends RefCounted
## STIMME KLEIN MACHEN (fuer stimme.gd): 16 kHz mono, je Paket 512 Werte = 32 ms, im Schnitt 75 bis 95 Byte (rund 20 bis 24 kbit/s, mit allen Umschlaegen etwa 32 bis 36). Reines GDScript, laeuft nur im Tonfaden.
## Der Weg: Fenster und MDCT (256 Linien je 16 ms, zwei Bloecke je Paket) -> 25 Baender, je Band die Lautstaerke in 3-dB-Stufen -> der Rest so grob, wie das Ohr es verzeiht (starke Baender feiner) -> Bereichskodierer.
## Baender ohne eigene Werte fuellt der Empfaenger mit leisem Rauschen. Jedes Paket steht fuer sich: Geht eins verloren, stimmt das naechste trotzdem.
##   Geber.neu() · geber.packe(512 Werte -1..1) -> [Bytes, grobe Kopie]        Nehmer.neu() · nehmer.lies(Bytes, gewicht) -> 512 Werte · nehmer.luecke() -> 512 erfundene Werte fuer ein verlorenes Paket
##   gewicht = 256 Faktoren je Linie: So wird eine Stimme hinter einer Wand oder im Helm dumpf, ohne dass es mehr kostet
const N := 256
const JE := 512                              ## Werte je Paket
const BAND: Array[int] = [0, 2, 4, 6, 8, 10, 12, 14, 16, 19, 22, 26, 30, 35, 41, 48, 56, 66, 78, 92, 108, 128, 152, 180, 212, 232]
const NB := 25
const ZIEL := 860.0                          ## Bit je Paket, wenn richtig gesprochen wird
const MAX_B := 136                           ## mehr Byte hat ein Paket nie
const ZIEL2 := 400.0                         ## dasselbe noch einmal, nur grob: faehrt im naechsten Paket mit und springt ein, wenn dieses verloren geht
const MAX_B2 := 64
const A64 := 28                              ## wie viel genauer laute Baender kommen (von 64)
const SCHRAEG := 5                           ## je Band nach oben ein wenig groeber (von 64)
const RMAX := 6
const GMIN := 13                            ## feiner wird es nie: In Pausen und bei leisen Stellen schrumpfen die Pakete von selbst
## Haeufigkeiten, aufsummiert auf 4096. Zahlen fest im Text: Beide Seiten muessen genau dieselben haben
const HF: Array[int] = [0, 4, 9, 18, 34, 52, 72, 101, 145, 214, 304, 426, 594, 840, 1193, 1686, 2410, 2903, 3256, 3502, 3670, 3792, 3882, 3951, 3995, 4024, 4044, 4062, 4078, 4087, 4092, 4096]
const HT: Array[int] = [0, 20, 31, 41, 52, 66, 82, 103, 130, 166, 216, 293, 415, 622, 975, 1582, 2514, 3121, 3474, 3681, 3803, 3880, 3930, 3966, 3993, 4014, 4030, 4044, 4055, 4065, 4076, 4096]
const Q: Array[int] = [0, 3030, 3944, 4067, 4083, 4085, 4086, 4087, 4088, 4089, 4090, 4091, 4092, 4093, 4094, 4095, 4096,
	0, 2518, 3706, 3995, 4065, 4082, 4086, 4087, 4088, 4089, 4090, 4091, 4092, 4093, 4094, 4095, 4096,
	0, 2015, 3328, 3811, 3988, 4053, 4077, 4085, 4088, 4089, 4090, 4091, 4092, 4093, 4094, 4095, 4096,
	0, 1567, 2850, 3482, 3793, 3946, 4021, 4058, 4076, 4085, 4089, 4091, 4092, 4093, 4094, 4095, 4096,
	0, 1193, 2338, 3032, 3453, 3708, 3863, 3957, 4014, 4048, 4068, 4080, 4087, 4091, 4093, 4094, 4096,
	0, 866, 1848, 2520, 2991, 3322, 3554, 3717, 3831, 3911, 3967, 4006, 4033, 4052, 4065, 4074, 4096,
	0, 633, 1418, 2011, 2473, 2833, 3113, 3331, 3501, 3633, 3736, 3816, 3878, 3926, 3963, 3992, 4096,
	0, 458, 1069, 1560, 1971, 2316, 2605, 2847, 3050, 3220, 3362, 3481, 3581, 3664, 3734, 3792, 4096]
const EBIT: Array[float] = [1.26, 1.756, 2.275, 2.803, 3.333, 3.869, 4.419, 4.975]          ## erwartete Bit je Wert, R = -1 ... 6
## Tafeln und Umrechnung, einmal je Spiel (innere Klassen sehen nur andere innere Klassen, deshalb hier)
class Tafel:
	static var W := PackedFloat32Array()         ## Fenster
	static var D := PackedFloat32Array()         ## Drehwinkel vor und nach der FFT
	static var P2 := PackedFloat32Array()        ## 2^(i/2), i = -8 ...
	static var RA := PackedFloat32Array()        ## Rauschen
	static var _hf := PackedInt32Array(); static var _ht := PackedInt32Array(); static var _q := PackedInt32Array(); static var _bd := PackedInt32Array()
	## Einmal vor dem ersten Faden aufrufen (Hauptfaden)
	static func vorbereiten() -> void:
		if not W.is_empty(): return
		for n in 2 * N: var s := sin(PI * (n + .5) / (2.0 * N)); W.append(sin(PI * .5 * s * s))
		for n in N / 2: D.append(-PI * (4.0 * n + 1.0) / (4.0 * N))
		for i in 48: P2.append(pow(2.0, (i - 8) * .5))
		var z := RandomNumberGenerator.new(); z.seed = 7; for i in 1024: RA.append(z.randf_range(-1.0, 1.0))
		_hf = PackedInt32Array(HF); _ht = PackedInt32Array(HT); _q = PackedInt32Array(Q); _bd = PackedInt32Array(BAND)

	## DCT-IV der Laenge 256 ueber eine FFT mit 128 Punkten (Vector2 = komplexe Zahl). Hin und zurueck dasselbe
	static func dct4(u: PackedFloat32Array) -> PackedFloat32Array:
		var x := PackedVector2Array(); x.resize(128); var y := PackedVector2Array(); y.resize(128); var o := PackedFloat32Array(); o.resize(N); var d := D
		for n in 128: x[n] = Vector2(u[2 * n], u[255 - 2 * n]).rotated(d[n])
		var w := -TAU / 128.0
		for p in 32:
			var a := x[p]; var b := x[p + 32]; var c := x[p + 64]; var e := x[p + 96]; var s := a + c; var m := a - c; var t := b + e; var j := (b - e).orthogonal(); var i := p * 4
			y[i] = s + t; y[i + 1] = (m + j).rotated(w * p); y[i + 2] = (s - t).rotated(w * 2.0 * p); y[i + 3] = (m - j).rotated(w * 3.0 * p)
		w = -TAU / 32.0
		for p in 8:
			var w1 := w * p
			for q in range(p * 4, p * 4 + 4):
				var a := y[q]; var b := y[q + 32]; var c := y[q + 64]; var e := y[q + 96]; var s := a + c; var m := a - c; var t := b + e; var j := (b - e).orthogonal(); var i := q + p * 12
				x[i] = s + t; x[i + 4] = (m + j).rotated(w1); x[i + 8] = (s - t).rotated(w1 * 2.0); x[i + 12] = (m - j).rotated(w1 * 3.0)
		for q in 16:
			var a := x[q]; var b := x[q + 32]; var c := x[q + 64]; var e := x[q + 96]; var s := a + c; var m := a - c; var t := b + e; var j := (b - e).orthogonal()
			y[q] = s + t; y[q + 16] = m + j; y[q + 32] = s - t; y[q + 48] = m - j
			a = x[q + 16]; b = x[q + 48]; c = x[q + 80]; e = x[q + 112]; s = a + c; m = a - c; t = b + e; j = (b - e).orthogonal()
			y[q + 64] = s + t; y[q + 80] = (m + j).rotated(-PI * .25); y[q + 96] = (s - t).orthogonal(); y[q + 112] = (m - j).rotated(-PI * .75)
		for k in 64:
			var a := y[k]; var b := y[k + 64]; var g := (a + b).rotated(d[k]) * .08838834764831845; o[2 * k] = g.x; o[255 - 2 * k] = -g.y          # sqrt(2 / 256)
			g = (a - b).rotated(d[k + 64]) * .08838834764831845; o[2 * k + 128] = g.x; o[127 - 2 * k] = -g.y
		return o

static func vorbereiten() -> void: Tafel.vorbereiten()

class Geber:
	var _alt := PackedFloat32Array()         ## die letzten 256 Werte
	func _init() -> void: _alt.resize(N); _alt.fill(0.0)
	func neu() -> void: _alt.fill(0.0)
	## Mitten im Satz anfangen: Was davor kam, blendet ein, statt zu knacken
	func anlauf(x: PackedFloat32Array) -> void: if x.size() == JE: for i in N: _alt[i] = x[N + i] * i / float(N)
	## x = 512 Werte (-1..1). Heraus kommt der Klang von eben: 16 ms spaeter, weil die Fenster sich ueberlappen
	func packe(x: PackedFloat32Array) -> Array[PackedByteArray]:
		var h := _alt; h.append_array(x); _alt = h.slice(JE, JE + N); var w := Tafel.W; var bd := Tafel._bd
		var c: Array[PackedFloat32Array] = []; var e := PackedInt32Array(); e.resize(2 * NB)
		for f in 2:
			var o := f * N; var u := PackedFloat32Array(); u.resize(N)
			for n in 128:
				u[n] = -w[128 + n] * h[o + 383 - n] - w[127 - n] * h[o + 384 + n]
				u[128 + n] = w[n] * h[o + n] - w[255 - n] * h[o + 255 - n]
			var k := Tafel.dct4(u); c.append(k)
			for b in NB:
				var s := 0.0; var i0 := bd[b]; var i1 := bd[b + 1]
				for i in range(i0, i1): var v := k[i]; s += v * v
				e[f * NB + b] = clampi(roundi(log(s / (i1 - i0) * 1073741824.0 + 1e-9) * 1.4426950408889634), 0, 30)
		# Huellkurve: im ersten Block von Band zu Band, im zweiten gegen den ersten
		var vor := 12; var bits := 8.0; var sy := PackedInt32Array(); sy.resize(2 * NB)
		for i in 2 * NB:
			if i >= NB: vor = e[i - NB]
			var d := clampi(e[i] - vor, -15, 15); e[i] = vor + d; vor = e[i]; sy[i] = d + 15; bits += 3.1 + .62 * absi(d)
		return [_schreibe(c, e, sy, bits, ZIEL, MAX_B), _schreibe(c, e, sy, bits, ZIEL2, MAX_B2)]
	static func _schreibe(c: Array[PackedFloat32Array], e: PackedInt32Array, sy: PackedInt32Array, bits: float, ziel: float, max_b: int) -> PackedByteArray:
		var bd := Tafel._bd; var out := PackedByteArray(); var low := 0; var rg := 0xffffffff; var tab := Tafel._hf
		# Wie grob? Halbieren, bis die Bit reichen
		var lo := 0; var hi := 63; var g := 0; var ba := PackedInt32Array(); ba.resize(2 * NB)
		for i in 2 * NB: ba[i] = e[i] * A64 - (i if i < NB else i - NB) * SCHRAEG + 4096
		while lo < hi:
			g = (lo + hi) >> 1; var t := bits; var z0 := g * 32
			for i in 2 * NB:
				var r := (ba[i] - z0 >> 6) - 64
				if r >= -1: t += EBIT[(r if r < RMAX else RMAX) + 1] * (bd[i % NB + 1] - bd[i % NB])
			if t <= ziel: hi = g
			else: lo = g + 1
		g = maxi(lo, GMIN)
		var r0 := rg >> 6; low = r0 * g; rg = r0                                                      # erstes Zeichen: g
		for i in 2 * NB:
			if i == NB: tab = Tafel._ht
			var s := sy[i]; var a := tab[s]; var r := rg >> 12; low += r * a; rg = r * (tab[s + 1] - a)
			if low > 0xffffffff: low &= 0xffffffff; _uebertrag(out)
			while rg < 0x1000000: out.append(low >> 24); low = (low << 8) & 0xffffffff; rg <<= 8
		var q := Tafel._q; var z := 4096 - g * 32
		for f in 2:
			var k := c[f]
			for b in NB:
				var ee := e[f * NB + b]; var r := ((ee * A64 - b * SCHRAEG + z) >> 6) - 64; if r < -1: continue
				if r > RMAX: r = RMAX
				var inv := 32768.0 / Tafel.P2[ee - r + 8]; var o := (r + 1) * 17
				for i in range(bd[b], bd[b + 1]):
					var v := k[i] * inv; var s := int(absf(v) + .325); var esc := 0; if s > 14: esc = mini(s - 14, 4000); s = 15          # esc = 1 ... : Rest hinterher
					var a := q[o + s]; var rr := rg >> 12; low += rr * a; rg = rr * (q[o + s + 1] - a)
					if s > 0: rg >>= 1; if v < 0.0: low += rg
					if low > 0xffffffff: low &= 0xffffffff; _uebertrag(out)
					while rg < 0x1000000: out.append(low >> 24); low = (low << 8) & 0xffffffff; rg <<= 8
					if esc > 0:                                                                       # Laenge (Einsen), dann die Bits
						var n := 0; while esc >> (n + 1) > 0: n += 1
						for m in 2 * n + 1:
							var bit := (1 if m < n else 0) if m <= n else (esc >> (2 * n - m)) & 1; rg >>= 1; if bit: low += rg
							if low > 0xffffffff: low &= 0xffffffff; _uebertrag(out)
							while rg < 0x1000000: out.append(low >> 24); low = (low << 8) & 0xffffffff; rg <<= 8
			if out.size() > max_b: break
		low += 0xffffff; if low > 0xffffffff: low &= 0xffffffff; _uebertrag(out)
		out.append(low >> 24); if out.size() > max_b: out.resize(max_b)          # so gut wie nie: Den Rest liest der Empfaenger als Nullen, es klingt kurz duenner
		return out
	static func _uebertrag(o: PackedByteArray) -> void:
		var i := o.size() - 1
		while i >= 0 and o[i] == 255: o[i] = 0; i -= 1
		if i >= 0: o[i] += 1

class Nehmer:
	var _halb := PackedFloat32Array()        ## zweite Haelfte des letzten Blocks, wartet auf den naechsten
	var hist := PackedFloat32Array()         ## was zuletzt zu hoeren war (fuer Luecken), 768 Werte
	var _ra := 0
	var fehlt := 0                           ## so viele Pakete hintereinander sind erfunden
	var takt := 0                            ## gefundene Tonhoehe beim letzten Verlust (Werte je Schwingung)
	var _roh := PackedFloat32Array()
	func _init() -> void: _halb.resize(N); hist.resize(768); neu()
	func neu() -> void: _halb.fill(0.0); hist.fill(0.0); fehlt = 0
	func lies(b: PackedByteArray, gew: PackedFloat32Array) -> PackedFloat32Array:
		var out := PackedFloat32Array(); var n := b.size(); var bd := Tafel._bd; var ip := 4; var code := 0
		for i in 4: code = code << 8 | (b[i] if i < n else 0)
		var rg := 0xffffffff >> 6; var g := mini(code / rg, 63); code -= g * rg
		var e := PackedInt32Array(); e.resize(2 * NB); var vor := 12; var tab := Tafel._hf
		for i in 2 * NB:
			if i == NB: tab = Tafel._ht
			if i >= NB: vor = e[i - NB]
			var r := rg >> 12; var v := mini(code / r, 4095); var s := 15
			if v < tab[15]:
				s = 14; while tab[s] > v: s -= 1
			else: while tab[s + 1] <= v: s += 1
			code -= r * tab[s]; rg = r * (tab[s + 1] - tab[s]); vor = clampi(vor + s - 15, 0, 30); e[i] = vor
			while rg < 0x1000000: code = (code << 8 | (b[ip] if ip < n else 0)) & 0xffffffff; ip += 1; rg <<= 8
		var q := Tafel._q; var z := 4096 - g * 32; var ra := Tafel.RA; var rp := _ra
		for f in 2:
			var c := PackedFloat32Array(); c.resize(N); c.fill(0.0)
			for bb in NB:
				var ee := e[f * NB + bb]; var r := ((ee * A64 - bb * SCHRAEG + z) >> 6) - 64; var i0 := bd[bb]; var i1 := bd[bb + 1]
				if r < -1 or ip > n + 6:                                                              # nur Rauschen
					if ee > 1:
						var a := Tafel.P2[ee + 8] * (1.15 / 32768.0); for i in range(i0, i1): c[i] = ra[rp & 1023] * a * gew[i]; rp += 1
					continue
				if r > RMAX: r = RMAX
				var de := Tafel.P2[ee - r + 8] / 32768.0; var o := (r + 1) * 17; var nf := minf(.22 * de, Tafel.P2[ee + 8] * (.6 / 32768.0))
				for i in range(i0, i1):
					var rr := rg >> 12; var v := mini(code / rr, 4095); var s := 0
					while q[o + s + 1] <= v: s += 1
					code -= rr * q[o + s]; rg = rr * (q[o + s + 1] - q[o + s])
					if s == 0: c[i] = ra[rp & 1023] * nf * gew[i]; rp += 1
					else:
						rg >>= 1; var neg := code >= rg; if neg: code -= rg
						while rg < 0x1000000: code = (code << 8 | (b[ip] if ip < n else 0)) & 0xffffffff; ip += 1; rg <<= 8
						if s == 15:
							var m := 0; var x := 1
							while m < 12:
								rg >>= 1; var ei := code >= rg; if ei: code -= rg
								while rg < 0x1000000: code = (code << 8 | (b[ip] if ip < n else 0)) & 0xffffffff; ip += 1; rg <<= 8
								if not ei: break
								m += 1
							for k in m:
								rg >>= 1; x <<= 1; if code >= rg: code -= rg; x |= 1
								while rg < 0x1000000: code = (code << 8 | (b[ip] if ip < n else 0)) & 0xffffffff; ip += 1; rg <<= 8
							s = 14 + x
						var a := (s - .03) * de * gew[i]; c[i] = -a if neg else a
						continue
					while rg < 0x1000000: code = (code << 8 | (b[ip] if ip < n else 0)) & 0xffffffff; ip += 1; rg <<= 8
			out.append_array(_block(Tafel.dct4(c)))
		_ra = rp & 1023; fehlt = 0; _merke(out); return out
	## Aus den 256 Linien wieder Klang: Fenster drauf, mit der Haelfte von vorhin zusammenlegen
	func _block(y: PackedFloat32Array) -> PackedFloat32Array:
		var w := Tafel.W; var o := PackedFloat32Array(); o.resize(N); var h := _halb; var p := PackedFloat32Array(); p.resize(N)
		for n in 128:
			var a := y[128 + n]; o[n] = w[n] * a + h[n]; o[255 - n] = h[255 - n] - w[255 - n] * a
			var d := y[n]; p[127 - n] = -w[128 + n] * d; p[128 + n] = -w[127 - n] * d
		_halb = p; return o
	func _merke(x: PackedFloat32Array) -> void: var h := hist; h.append_array(x); hist = h.slice(h.size() - 768)
	## Verlorenes Paket: Die letzte Schwingung laeuft weiter und wird leiser. Der Uebergang zum naechsten echten Paket ist ohne Knacks, weil auch hier die Fenster-Haelften stimmen
	func luecke() -> PackedFloat32Array:
		if fehlt == 0: takt = tonhoehe(hist)
		fehlt += 1; var e := PackedFloat32Array(); e.resize(JE + N); var h := hist; var t := takt; var a := pow(.35, fehlt - 1); var a1 := pow(.35, fehlt) if fehlt < 4 else 0.0; var hn := h.size()
		if fehlt == 1:                                                                                # eine Schwingung, am Ende so verschliffen, dass sie nahtlos wieder von vorn beginnt
			_roh = h.slice(hn - t); var m := t >> 2; for i in m: var u := (i + 1.0) / m; _roh[t - m + i] = _roh[t - m + i] * (1.0 - u) + h[hn - t - m + i] * u
		var r := _roh; var lauf := ((fehlt - 1) * JE) % t
		for i in JE + N: e[i] = r[(lauf + i) % t] * lerpf(a, a1, minf(1.0, i / 512.0))
		var out := PackedFloat32Array(); var w := Tafel.W
		for f in 2:
			var o := PackedFloat32Array(); o.resize(N); var p := PackedFloat32Array(); p.resize(N); var hb := _halb; var k := f * N
			for n in 256:
				o[n] = hb[n] + w[n] * (w[n] * e[k + n] - w[255 - n] * e[k + 255 - n])
				var v := w[255 - n]; p[n] = v * (v * e[k + N + n] + w[n] * e[k + 511 - n])
			_halb = p; out.append_array(o)
		_merke(out); return out
	## Laenge einer Schwingung (40 bis 320 Werte = 400 bis 50 Hz) am Ende von h
	static func tonhoehe(h: PackedFloat32Array) -> int:
		var n := h.size(); var best := 160; var bw := -1.0; var i0 := n - 256
		for gang in 2:
			var von := 40 if gang == 0 else maxi(40, best - 3); var bis := 320 if gang == 0 else mini(320, best + 3); var schritt := 4 if gang == 0 else 1; if gang == 1: bw = -1.0
			for l in range(von, bis + 1, schritt):
				var s := 0.0; var m := 1e-9
				for i in range(i0, n, 4 if gang == 0 else 2): var y := h[i - l]; s += h[i] * y; m += y * y
				var c := s * absf(s) / m; if c > bw: bw = c; best = l
		return best
	## Nach dem letzten Wort: der ausklingende Rest (256 Werte), danach ist Ruhe
	func rest() -> PackedFloat32Array: var o := _halb.duplicate(); neu(); return o
