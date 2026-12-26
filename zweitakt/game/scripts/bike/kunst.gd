extends RefCounted
## Zaehlt mit, was der Fahrer gerade kann: Wheelie, Scrape, Stoppie, Drift, Burnout, Sprung. Nur fuer die Anzeige (bike_state.gd kunst_*), Punkte und Geld macht crash.gd _stunts.
## Je Art: ab so viel Sekunden und Metern gilt es · so lange darf es kurz abreissen (s) · Name des Rekords in Game.state.stats · es zaehlen "m" oder "s" · kleinster Wert, der ein Rekord sein kann
const ARTEN := {
	wheelie = [0.40, 2.0, 0.25, "wheelie_m", "m", 15.0],
	scrape = [0.25, 0.5, 0.60, "scrape_m", "m", 5.0],
	stoppie = [0.35, 0.8, 0.20, "stoppie_m", "m", 5.0],
	drift = [0.45, 3.0, 0.35, "drift_m", "m", 15.0],
	burnout = [0.60, 0.0, 0.50, "burnout_s", "s", 5.0],
	sprung = [0.35, 0.0, 0.0, "sprung_m", "m", 5.0]}
const VORRANG := ["sprung", "scrape", "wheelie", "stoppie", "burnout", "drift"]       ## laeuft mehreres, gewinnt das erste
## Wheelie und Scrape sind EIN Kunststueck: Meter und Sekunden laufen beim Wechsel weiter (_km, _ks). Ein kurzer Hopser darin (Bordstein, Welle) unterbricht nicht
const KETTE := ["wheelie", "scrape"]; const HOPSER := 0.8
var _t := {}; var _m := {}; var _weg := {}; var _alt := {}; var _km := 0.0; var _ks := 0.0; var _krek := false

func leer(st: RefCounted) -> void: _t.clear(); _m.clear(); _weg.clear(); _alt.clear(); _km = 0.0; _ks = 0.0; _krek = false; st.kunst = ""

func tick(b: RigidBody3D, dt: float) -> void:
	var st: RefCounted = b.st; if st.crashed: leer(st); return
	var v := Vector2(b._v.x, b._v.z).length(); var luft: bool = st.airborne and not b.huepfer
	var an := {
		sprung = luft, scrape = b.scrape, wheelie = st.wheelie, stoppie = st.stoppie,
		burnout = st.contact_r and st.spin_r > 3.0 and v < 5.0,
		drift = st.contact_r and absf(st.slip_side) > 1.6 and v > 4.0 and not st.wheelie}
	st.kunst = ""; if an.wheelie or an.scrape: _km += v * dt; _ks += dt
	for k: String in VORRANG:
		var a: Array = ARTEN[k]; var kette: bool = k in KETTE
		if an[k]: _t[k] = _t.get(k, 0.0) + dt; _m[k] = _m.get(k, 0.0) + v * dt; _weg[k] = 0.0
		elif _t.has(k):
			_weg[k] += dt * (a[2] / HOPSER if kette and luft else 1.0)
			if _weg[k] > a[2]:
				if _t[k] >= a[0] and _m[k] >= a[1] and k in ["stoppie", "drift", "burnout", "sprung"]: b.crash._stat(b, a[3], _m[k] if a[4] == "m" else _t[k])      # die anderen speichert crash.gd selbst
				_t.erase(k); _m.erase(k); _weg.erase(k); _alt.erase(k); continue
		else: continue
		if not _alt.has(k): var s: Variant = b._game("state"); _alt[k] = float(s.stats.get(a[3], 0.0)) if s is Dictionary and s.has("stats") else 0.0
		if k == "sprung" and _t[k] < HOPSER and _t.has("wheelie"): continue
		if st.kunst == "" and _t[k] >= a[0] and _m[k] >= a[1]:
			st.kunst = k; st.kunst_m = _km if kette else _m[k]; st.kunst_s = _ks if kette else _t[k]; var w: float = _t[k] if a[4] == "s" else _km if k == "wheelie" else _m[k]
			st.kunst_rekord = w > maxf(_alt[k], a[5]) or kette and _krek; if kette: _krek = st.kunst_rekord
	if not _t.has("wheelie") and not _t.has("scrape"): _km = 0.0; _ks = 0.0; _krek = false
