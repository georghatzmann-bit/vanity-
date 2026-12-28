extends "res://scripts/bike/strom.gd"
## AKKU DES VIERRADS (Rocks). Keine Fahrstufen: Tempo und Kraft bestimmt nur das Tuning. Gespeichert wie bei der E Ride in bikes.<id>.akku, Laden: bike/laden.gd
##   Verbrauch = was der Motor wirklich leistet, durch den Wirkungsgrad, dazu NEBEN je km (Licht, Heizung, Anfahren): 72 Wh/km bei 45 km/h, also 75 km mit dem Serienakku
const SCHWACH := 0.20                        ## darunter nur noch 60 % Kraft ("Schildkroete", wie in echt)
const NEBEN := 21.0                          ## Wh je km
const WIRK := 0.944                          ## Akku -> Motor
const LADE := 0.80                           ## so viel kommt beim Bremsen im Akku an
func setup(b: Node) -> void:
	id = str(b.cfg.get("bike", "")); _wh = maxf(float(b.p.akku_wh), 100.0); _grenze = float(b.p.v_grenze); eigen = not bool(b.cfg.get("leihe", false)) and not b.remote and not eintrag(id).is_empty()
	var e := eintrag(id) if eigen else b.cfg as Dictionary; akku = clampf(float(e.get("akku", 1.0)), 0.0, 1.0); stufe = ""; _warn = 1.0 if akku > SCHWACH else akku; _alt = akku; _setze(b)
func _setze(b: Node) -> void:
	var k := 1.0 if akku > SCHWACH else 0.6; var t := _grenze
	if akku <= 0.0: k = 0.25; t = NOT_KMH
	b.motor.kraft_x = k; b.motor.tempo = t / 3.6; b.motor.leer = akku <= 0.0; b.st.akku = akku; b.st.fahrstufe = stufe
func takt(b: Node, dt: float) -> void:
	var m: RefCounted = b.motor; var ds: float = absf(b.st.speed) * dt; var alt := akku; var j: float = m.arbeit; m.arbeit = 0.0
	if not frei: akku = clampf(akku - ((j / WIRK if j > 0.0 else j * LADE) / 3600.0 + ds * 0.001 * NEBEN) / _wh, 0.0, 1.0)
	if akku != alt: _setze(b)
	_merk += dt
	if _merk > 1.0:
		_merk = 0.0; if not eigen: return
		var e := eintrag(id); if e.is_empty(): return
		if absf(float(e.get("akku", 1.0)) - _alt) > 0.0005: akku = clampf(float(e.akku), 0.0, 1.0); _setze(b)      # laden.gd oder die Garage hat inzwischen geladen
		e.akku = akku; _alt = akku; _warnen(b)
func _warnen(b: Node) -> void:
	if akku > 0.25: _warn = 1.0
	if not b.crash.mine(b): return
	if akku <= 0.0 and _warn > 0.0: _warn = 0.0; b._emit("toast", ["Akku leer", "Er schafft noch 25 km/h. Lade daheim oder an einer Ladesäule.", "bad"])
	elif akku > 0.0 and akku <= SCHWACH and _warn > SCHWACH: _warn = SCHWACH; b._emit("toast", ["Akku wird schwach", "Er zieht jetzt weniger. Reicht noch rund %d Kilometer." % maxi(1, roundi(akku * _wh / 72.0)), "warn"])
func schalten(_b: Node, _d: int) -> void: pass
func lernen(_b: Node, _dt: float) -> void: pass
