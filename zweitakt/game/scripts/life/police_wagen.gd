extends AnimatableBody3D
## Ein Streifenwagen: Fahrer-Kopf (Linie halten, bremsen, ausweichen, wenden) und Fahrphysik (Einspurmodell mit Reifengrenze, Federung).
## Die Regie (police.gd) gibt nur vor: linie, stil, folge, tempo_max. Der Wagen bleibt immer auf dem Strassennetz und faehrt nie in das Moped.
## RAEDER AUF DER FAHRBAHN (0.2.2): _daneben() misst jedes Rad gegen die Strassendaten (police_netz.gd rand()). Wenden, Ausweichen, Ueberholen und Sperren rechnen damit,
## und _fahren() laesst als letzte Sicherung nie ein Rad weiter von der Strasse herunter.
const Netz := preload("res://scripts/life/police_netz.gd")
const Kram := preload("res://scripts/life/police_kram.gd")
# Masse des Kombis. Das Kraftrad (police_kraftrad.gd) setzt eigene, sonst aendert sie niemand
var RADSTAND := 2.79
var SPUR := 0.79                               ## halbe Spurweite
var HALB := 0.94                               ## halbe Breite
var BUG := 3.66                                ## Hinterachse bis Stossstange vorn
var HECK := 1.02                               ## Hinterachse bis Stossstange hinten
var LENK_MAX := 0.62
var BUG_L := 2.5                               ## halbe Laenge fuer die Vorausrechnung an Kreuzungen
var LEISTUNG := 51.7                           ## W je kg
var DUENN := 1.0                               ## Tastkugeln schmaler
var UE_BREIT := 2.45; var UE_RAND := 0.97       ## so breit (halbe Strasse) muss es zum Ueberholen sein; Abstand Wagenmitte zum Rand
var DANEBEN := 2.08                            ## Mitte Wagen bis Mitte Moped beim Vorbeifahren
var ENG := 1.0                                 ## so viel schneller als ein Kombi auf schmalen Wegen
var krad := false
const G := 9.81
## aq = Querbeschleunigung in Kurven, ab = Bremsen, ag = Gas (m/s2), limit = Anteil vom Tempolimit (0 = Sonderrechte), vmax m/s
const STIL := {
	streife = {aq = 2.3, ab = 2.4, ag = 1.7, limit = 0.96, vmax = 28.0},
	neugierig = {aq = 3.2, ab = 3.4, ag = 2.6, limit = 1.12, vmax = 28.0},
	anhalten = {aq = 4.4, ab = 5.0, ag = 3.4, limit = 0.0, vmax = 22.0},
	jagd = {aq = 6.1, ab = 7.2, ag = 4.6, limit = 0.0, vmax = 21.5},
	suche = {aq = 3.6, ab = 4.0, ag = 2.6, limit = 0.0, vmax = 15.0}}

var netz: Netz
var nr := 0
var linie: Netz.Linie = null
var s := 0.0                                   ## Fortschritt auf der Linie (m)
var stil: Dictionary = STIL.streife
var tempo_max := 99.0
var folge := {}                                ## {pos, vel, ab} Moped, zu dem Abstand gehalten wird
var steht_bis := 0.0                           ## Haltezeit an Kreuzung
var sonder := false                            ## Blaulicht an, Sonderrechte
var fern := false                              ## weit weg und unsichtbar: nur auf der Linie schieben
var parken := false                            ## Handbremse, Motor aus
# Fahrzustand
var p := Vector2.ZERO                          ## Hinterachse
var h := Vector2(0, -1)                        ## Blickrichtung
var v := 0.0; var a := 0.0; var lenk := 0.0; var gier := 0.0; var aq := 0.0
var gas := 0.0; var bremse := 0.0; var schlupf := 0.0
var y := 0.0
var versatz := 0.0; var _vz := 0.0             ## seitliches Ausweichen (+ = rechts)
var zu := false                                ## hier ist kein Durchkommen (das Stueck ist aus dem Netz genommen): die Regie sucht einen anderen Weg
var wendet := 0                                ## 0 nein, 1 vor, -1 zurueck
var fest := 0.0                                ## Sekunden ohne Vorankommen, obwohl er will
var rueck := 0.0                               ## Sekunden Rueckwaertsfahren zum Freikommen
var blinker := 0                               ## -1 links, 1 rechts, 2 beide
var hindernis: Object = null; var luft := 99.0 ## naechstes Hindernis auf der Linie und Abstand
var umfeld: Array = []                         ## Autos in der Naehe ohne Blechkoerper (Koerper gibt es nur dicht am Spieler): {p, h, v, bug, heck, breit}
var wege: Node = null                         ## Verkehr (fuer den Fahrweg langer Wagen), setzt police.gd zusammen mit umfeld
var _lass_t := 0.0; var _nur_platz := false; var _lass_n := 0; var _lass_p := Vector2.INF; var _lass_w := 0.0
var _stau_t := 0.0                            ## Sekunden hinter wartenden Autos
var zaehler := {wenden = 0, zurueck = 0, ausweichen = 0, beruehrt = 0}
var _wunsch := 0.0
var _roll := 0.0; var _rollv := 0.0; var _nick := 0.0; var _nickv := 0.0; var _hub := 0.0; var _hubv := 0.0
var rad_y := [0.0, 0.0, 0.0, 0.0]              ## Bodenhoehe je Rad: vl, vr, hl, hr
var rad_dreh := 0.0
var _w_basis := Vector2.ZERO; var _w_n := Vector2.RIGHT; var _w_b := 3.0; var _w_seite := -1.0; var _w_t := 0.0; var _w_wechsel := 0; var _w_weg := 0.0; var _w_leer := 0; var _eck_t := 0.0; var _woran := 0
var _halt_i := -1; var _halt_ok := -1
var _q := PhysicsShapeQueryParameters3D.new(); var _kugel := SphereShape3D.new()
var _t_plan := 0.0; var _t_seh := 0.0; var _frei_t := 0.0
var _versuche := 0
var halt_bei := Vector2.INF                    ## hier rechts am Rand anhalten und parken (Weltort nahe der Linie)
var _halt_s := -1.0

# Verfolgung
var schwimm := 0.0                             ## Driftwinkel: so weit zeigt das Blech in die Kurve hinein
var ueber := 0                                 ## 0 dahinter, 1 neben dem Moped vorbei, 2 davor und langsamer werden, 3 faehrt schon vor ihm her und laesst ihn auflaufen
var _ue_t := 0.0; var _ue_v := 0.0; var _ue_seite := -1.0; var _ue_pause := 0.0
var quer := {}; var steht_quer := false        ## Handbremskurve in die Sperre, dann steht er quer

func _init() -> void:
	collision_layer = 8; collision_mask = 0; sync_to_physics = false; set_meta("polizei", true); set_meta("velocity", Vector3.ZERO); set_meta("surface", "metal")
	_formen(); _kugel.radius = 1.04; _q.shape = _kugel; _q.collision_mask = 2 | 8 | 16 | 32
func _formen() -> void:
	# drei Kaesten: Unterteil, Kabine, Lichtbalken - so bleibt das Moped nicht an einer Ziegelsteinform haengen
	for f: Array in [[Vector3(1.84, .62, 4.62), Vector3(0, .56, 0)], [Vector3(1.55, .62, 2.75), Vector3(0, 1.16, .32)]]:
		var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = f[0]; c.shape = b; c.position = f[1]; add_child(c)

func _ready() -> void: _q.exclude = [get_rid()]

# ================================================================ Setzen und Linie
func setze(l: Netz.Linie, ab := 0.0) -> void:
	linie = l; s = clampf(ab, 0.0, maxf(0.0, l.n() - 2.0)); h = l.richtung(int(s)); p = l.punkt(s) - h * 1.4; v = 0.0; a = 0.0; lenk = 0.0; gier = 0.0; versatz = 0.0; _vz = 0.0; wendet = 0; fest = 0.0; rueck = 0.0; _halt_ok = -1; _halt_i = -1; _versuche = 0; ueber = 0; quer = {}; steht_quer = false; schwimm = 0.0
	var m := mitte(); y = netz._y(m.x, m.y); _hub = y; _hubv = 0.0; _stellen(0.0); reset_physics_interpolation()

## false = nimmt er (noch) nicht
func neue_linie(l: Netz.Linie) -> bool:
	if l == null or l.n() < 4: return false
	var alt := linie; var alt_s := s; linie = l; s = _aufspringen()
	if v > 4.0 and not fern and alt != null and alt.n() > 4 and wendet == 0 and ueber == 0:      # Spitzkehre dicht vor der Nase, die er nicht mehr schafft: auf der alten Linie bleiben, gleich wird neu geplant
		if not _schaffbar(linie, s) and alt.n() - alt_s > 20.0 and _schaffbar(alt, alt_s): linie = alt; s = alt_s; return false
	if not krad and not fern and not zu and fest < 2.0 and wendet == 0 and rueck <= 0.0 and alt != null and alt.n() - alt_s > 25.0 and alt.breite[int(alt_s)] < 2.4:          # in einer Gasse dreht kein Kombi um: erst hinausfahren
		if h.dot(l.richtung(int(s) + 3)) < -0.25 and h.dot(alt.richtung(int(alt_s) + 3)) > 0.5: linie = alt; s = alt_s; return false
	_halt_i = -1; _halt_ok = -1; _halt_suchen()
	if not quer.is_empty() or steht_quer: return true
	var r := l.richtung(int(s) + 3)
	if h.dot(r) < -0.25 and not fern: _wenden_an(r)
	elif wendet != 0 and h.dot(r) > 0.75: wendet = 0
	return true

## Bekommt er den Wagen vor der naechsten engen Kurve noch langsam genug?
func _schaffbar(l: Netz.Linie, ab_s: float) -> bool:
	var ab: float = stil.ab; var i := int(ab_s)
	for j in range(0, mini(int(v * v / (2.0 * ab)) + 3, l.n() - 1 - i)):
		var k := l.k[i + j]; if k > 0.12 and v * v > float(stil.aq) / k * 1.25 + 1.7 * ab * maxf(0.0, j - 2.0): return false          # mit etwas Reserve, sonst rutscht er 70 cm neben die Linie
	return true

## Naechster Punkt der neuen Linie in Fahrtrichtung (Linien koennen sich kreuzen oder zurueckfuehren)
func _aufspringen() -> float:
	var q := mitte(); var bi := 0; var bw := 1e9
	for i in range(0, linie.n() - 1):
		var d := linie.p[i].distance_to(q)
		var w := d + i * 0.02 + (6.0 if (linie.p[i + 1] - linie.p[i]).dot(h) < 0.0 else 0.0)
		if w < bw: bw = w; bi = i
	return float(bi)

func parke_bei(q: Vector2) -> void: halt_bei = q; _halt_suchen()
## Sofort geparkt rechts am Rand aufstellen (nur, wo gerade keiner hinsieht). false = da steht schon etwas
func parke_sofort(l: Netz.Linie, wo: float) -> bool:
	setze(l, wo); var c := clampf(_breite(s) - _rechts_jetzt(s) - 0.85, 0.0, 2.6); p += Vector2(-h.y, h.x) * c; versatz = c; _vz = c; halt_bei = Vector2.INF; _halt_s = -1.0; parken = true; _stellen(0.0); reset_physics_interpolation()
	return not _steckt() and _daneben(p, h) < 0.02
func _halt_suchen() -> void:
	_halt_s = -1.0
	if halt_bei == Vector2.INF or linie == null: return
	var i := _naechster(halt_bei, int(s), linie.n() - 1)
	if linie.p[int(i)].distance_to(halt_bei) < 9.0 and i > s + 3.0: _halt_s = i

func _naechster(q: Vector2, von: int, bis: int) -> float:
	var bi := von; var bd := 1e9
	for i in range(maxi(0, von), mini(linie.n() - 1, bis) + 1):
		var d := linie.p[i].distance_squared_to(q)
		if d < bd: bd = d; bi = i
	return float(bi)

func rest() -> float: return 0.0 if linie == null else linie.n() - 1.0 - s
func mitte() -> Vector2: return p + h * (RADSTAND * 0.5)
func bug() -> Vector2: return p + h * BUG
func auge() -> Vector3: var m := p + h * 1.5; return Vector3(m.x, _hub + 1.32, m.y)
func kmh() -> float: return absf(v) * 3.6

# ================================================================ Takt
var _spar := 0.0; var _ruhig := 0.0; var _t_rad := 0.0; var _weit := false; var _halb := false; var _achse := 0
func takt(dt: float) -> void:
	# Unsichtbar oder geparkt: viermal in der Sekunde reicht
	_ruhig = _ruhig + dt if parken and absf(v) < 0.01 and not sonder and rueck <= 0.0 and wendet == 0 else 0.0
	if fern or _ruhig > 2.0:
		_spar += dt
		if _spar < 0.25: return
		dt = _spar; _spar = 0.0
		if fern: _fern(dt); return
		dt = 0.033
	if not quer.is_empty(): _quer_takt(dt); _stellen(dt); return
	if steht_quer: v = 0.0; a = 0.0; gas = 0.0; bremse = 0.3; schlupf = 0.0; fest = 0.0; _stellen(dt); return
	var ab_ := float(get_meta("abstand", 0.0)); _weit = not sonder and ab_ > 70.0; _halb = ab_ > 75.0; _t_plan -= dt          # _halb: in der Jagd, aber so weit weg, dass man die Raeder nicht sieht
	if _t_plan <= 0.0: _t_plan = 0.066 if _weit else 0.05 if _halb else 0.033; _planen(_t_plan)
	_fahren(dt); _klemmt(dt); _stellen(dt)

## Unsichtbar weit weg: auf der Linie mitlaufen, ohne Kollision und Federung
func _fern(dt: float) -> void:
	if linie == null or linie.n() < 4: return
	if parken: v = 0.0; a = 0.0; return                                             # bleibt genau da stehen, auch am Rand
	var i := int(s); var z := minf(linie.v[mini(i, linie.n() - 1)] * maxf(0.9, float(stil.limit)), float(stil.vmax)) if not parken else 0.0
	z = minf(z, minf(sqrt(2.2 / maxf(linie.k[mini(i, linie.n() - 1)], 0.0005)), tempo_max)); v = move_toward(v, z if rest() > 2.0 else 0.0, 2.5 * dt); s = minf(s + v * dt, linie.n() - 1.5)
	h = linie.richtung(int(s)); p = linie.punkt(s) - h * 1.4; versatz = 0.0; _vz = 0.0; var m := mitte(); y = netz._y(m.x, m.y); _hub = y; _hubv = 0.0; lenk = 0.0; aq = 0.0; a = 0.0; _stellen(dt)

# ---------------------------------------------------------------- Fahrer
func _planen(dt: float) -> void:
	if linie == null or linie.n() < 4 or parken: _wunsch = 0.0; return
	if rueck > 0.0: _rueckwaerts(dt); return
	if _nur_platz:                                                # hat Platz gemacht: warten, bis der andere vorbei ist
		_lass_w -= dt; _wunsch = 0.0; if _lass_w <= 0.0 or not _wer_quert(): _nur_platz = false; _lass_t = 0.0
		return
	if wendet != 0: _wenden(dt); return
	var n := linie.n(); s = _naechster(mitte(), int(s) - 2, int(s) + 9); var i := int(s)
	# Tempo: Limit, Kurven und Ende der Linie, jeweils so frueh bremsen, wie es der Fahrstil will
	var ab: float = stil.ab; var vz := minf(float(stil.vmax), tempo_max); var weit := v * v / (2.0 * ab) + 9.0; var j := 0.0; var lf: float = stil.limit; var grip := _grip()
	while j < weit and i + int(j) < n:
		var q := i + int(j); var z := sqrt(float(stil.aq) * grip / maxf(linie.k[q], 0.0004))
		if lf > 0.0: z = minf(z, linie.v[q] * lf)
		else: z = minf(z, linie.vj[q] * ENG)
		if linie.k[q] > 0.04 and linie.knapp[q]: z *= 0.72                          # Zaun oder Hausecke dicht an der Kurve: Bei 30 km/h traegt es ihn 60 cm hinaus
		if linie.k[q] > 0.09 and (not sonder or linie.breite[q] < 3.1):                                                             # enge Altstadtecke: in Ruhe herum, sonst traegt es ihn weit hinaus
			var kn := clampf((linie.k[q] - 0.09) / 0.10, 0.0, 1.0); z = minf(z, lerpf(3.4, 2.3, kn) if not sonder else lerpf(5.6, 4.0, kn) * ENG)
		vz = minf(vz, sqrt(z * z + 2.0 * ab * 0.8 * maxf(0.0, j - 1.5))); j += 1.0 + v * 0.06
	vz = minf(vz, sqrt(2.0 * ab * 0.7 * maxf(0.0, n - 2.0 - s - 2.4)))
	if not krad and absf(lenk) > 0.12: vz = minf(vz, maxf(2.6, sqrt(float(stil.aq) * 1.25 * grip * RADSTAND / tan(absf(lenk)))))      # erst Gas geben, wenn die Raeder wieder gerade stehen (sonst 5 m/s2 quer aus der engen Ecke heraus)
	if _halt_s >= 0.0 and halt_bei == Vector2.INF: _halt_s = -1.0          # Parkplatz abgesagt (Einsatz)
	if _halt_s >= 0.0:
		var d := _halt_s - s
		if d < 26.0 and d > 4.0 and _vz <= 0.0:
			var c := clampf(_breite(_halt_s) - _rechts_jetzt(_halt_s) - 0.85, 0.0, 2.6)
			if _bahn_frei(maxf(s + 2.0, _halt_s - 7.0), _halt_s + 4.0, c, false): _vz = c; _frei_t = -30.0
		vz = minf(vz, sqrt(2.0 * ab * 0.55 * maxf(0.0, d)))
		if d < 0.6 and v < 0.25: _halt_s = -1.0; halt_bei = Vector2.INF; parken = true; _frei_t = 0.0
	var frei := vz
	if lf > 0.0: vz = minf(vz, _kreuzung(i))
	vz = minf(vz, _querverkehr(i, ab))
	_t_seh -= dt
	if _t_seh <= 0.0: _t_seh = 0.066 if luft < 90.0 or not _halb else 0.1; _schauen(i, maxf(weit + 4.0, 9.0), frei)
	if not is_instance_valid(hindernis): hindernis = null                      # Moped oder Auto kann seit dem letzten Hinsehen geloescht sein
	if luft < 90.0:
		var hv := _tempo_von(hindernis)
		vz = minf(vz, sqrt(maxf(0.0, hv * absf(hv) + 2.0 * ab * 0.75 * maxf(0.0, luft - 2.2 - maxf(0.0, hv) * 0.5))))
	_ue_pause = maxf(0.0, _ue_pause - dt)
	if folge.is_empty(): ueber = 0
	else: var ue := _ueberholen(dt); vz = minf(vz, ue if ue >= 0.0 else _abstand())
	if sonder and ueber == 0: vz = _neben(vz)
	vz = _wird_ueberholt(vz, dt)
	_wunsch = maxf(0.0, vz)
	# Steht er dicht vor einem Auto, das quer oder entgegen will und seinetwegen auch nicht weiterkommt: ein Stueck zurueck und durchlassen
	if v < 0.3 and luft < 2.2 and _im_verkehr(hindernis) and hindernis is RefCounted and absf(float(hindernis.v)) < 0.6 and (hindernis.h as Vector2).dot(h) < 0.6: _lass_t += dt
	elif v < 0.3 and v > -0.1 and luft < 4.0 and _streift_nase(): _lass_t = maxf(_lass_t, 0.0) + dt * 5.0          # einer faehrt gleich an der Nase entlang: sofort ein Stueck zurueck
	else: _lass_t = move_toward(_lass_t, 0.0, dt * 0.5)
	if _lass_t > (1.6 if sonder else 2.6) and _platz_hinten(): _lass_n = _lass_n + 1 if p.distance_to(_lass_p) < 14.0 else 0; _lass_p = p; _lass_t = -1.0; rueck = minf(1.8 + 1.5 * _lass_n, 6.0); _lass_w = 3.0 + 2.0 * _lass_n; _nur_platz = true; zaehler.platz = int(zaehler.get("platz", 0)) + 1; return
	# Haengt er fest?
	_eck_t = maxf(0.0, _eck_t - dt)
	if _im_verkehr(hindernis) and luft < 12.0 and _stau_t < 40.0: fest = maxf(0.0, fest - dt)              # steht nur in der Schlange
	elif frei > 1.5 and _wunsch < 0.4 and v < 0.3 and steht_bis <= 0.0 and (folge.is_empty() or _ist_fest(hindernis) and luft < 3.0): fest += dt
	elif _wunsch > 1.0 and v < 0.45: fest += dt                                       # auch wer nur am Bordstein entlangkriecht, haengt fest
	elif v > 1.0: fest = maxf(0.0, fest - dt * 2.0)
	if fest > (0.9 if sonder else 3.0) and _eck_t > 0.0 and _quer_n < 3 and i < n - 4 and absf(h.angle_to(linie.richtung(i))) > 0.6 and not _im_verkehr(hindernis): _quer_n += 1; fest = 0.0; _wenden_an(linie.richtung(mini(n - 2, i + 4))); return          # steht quer mit der Nase an der Wand: rangieren, nicht druecken
	if fest > (1.6 if sonder else 5.0) and _versuche < 3 and not _im_verkehr(hindernis) and _platz_hinten(): fest = 0.4 if sonder else 2.0; _versuche += 1; rueck = 2.4; zaehler.zurueck += 1
	elif fest > (1.6 if sonder else 5.0) and (_ist_fest(hindernis) and luft < 3.0 or _eck_t > 0.0) and i < n - 2:                  # dreimal probiert oder kein Platz nach hinten: das Stueck ist zu
		var ki := linie.id[i + int(minf(luft + 3.0, n - 2.0 - i))]; if ki < linie.ids.size() - 1: netz.dicht(linie.ids[ki], linie.ids[ki + 1]); zaehler.dicht = int(zaehler.get("dicht", 0)) + 1
		fest = 0.0; _versuche = 0; zu = true
	if v > 4.0: _versuche = 0; _quer_n = 0
	# Lenken: Zielpunkt auf der Linie voraus, seitlich versetzt
	# Lenken: Die Wagenmitte bleibt auf der Linie. Kruemmung ein Stueck voraus (die Lenkung braucht einen Moment), dazu Richtung und Ablage. Ein Zielpunkt weit voraus wuerde jede Ecke schneiden
	var u := linie.punkt(minf(s + 2.5, n - 1.0)) - linie.punkt(maxf(0.0, s - 1.5)); var r := u.normalized() if u.length_squared() > 0.2 else linie.richtung(i); var q0 := linie.punkt(s) + Vector2(-r.y, r.x) * versatz; var ab_l := (mitte() - q0).dot(Vector2(-r.y, r.x))
	var kr := _kruemmung(s + 0.8 + v * 0.22); var w := h.angle_to(r); var kv := versatz - _versatz_alt; _versatz_alt = versatz; var schraeg := clampf(atan2(kv / maxf(dt, 0.001), maxf(v, 2.0)), -0.35, 0.35)
	_lenken_auf(atan(RADSTAND * kr) + 1.25 * (w + schraeg - _kruemmung(s) * RADSTAND * 0.5) - clampf(atan(2.1 * ab_l / (absf(v) + 2.2)), -0.75, 0.75), dt)
	if absf(w) > 1.9 and v < 3.0 and i < n - 4: _wenden_an(linie.richtung(mini(n - 2, i + 4)))
	_blinken(i)

## Kruemmung der Linie mit Vorzeichen (+ = rechts), ueber drei Meter gemittelt
var _versatz_alt := 0.0
func _kruemmung(wo: float) -> float:
	var i := clampi(int(wo), 2, maxi(2, linie.n() - 3)); if linie.n() < 6: return 0.0
	var a0 := linie.p[i] - linie.p[i - 2]; var b0 := linie.p[mini(i + 2, linie.n() - 1)] - linie.p[i]; var l := (a0.length() + b0.length()) * 0.5
	return a0.angle_to(b0) / l if l > 0.5 else 0.0

## Wie weit steht das schlimmste Rad neben der Fahrbahn (m, <= 0 = alle drauf)? _hin zeigt danach zurueck auf die Strasse
var _hin := Vector2.ZERO
func _daneben(pn: Vector2, hn: Vector2) -> float:
	var qn := Vector2(-hn.y, hn.x) * (SPUR + 0.06); var schlimm := -9.0
	for ax: Vector2 in [pn, pn + hn * RADSTAND]: for x: Vector2 in [ax + qn, ax - qn]:
		var e := netz.rand(x); if e > schlimm: schlimm = e; if e > 0.0: _hin = (netz.hin - x).normalized()
	return schlimm

func _grip() -> float:
	var nass := float(get_meta("nass", 0.0)); return 1.0 - 0.28 * nass

func _lenken_auf(z: float, dt: float) -> void:
	if float(stil.limit) > 0.0 and v > 6.0: var zg := atan(float(stil.aq) * 1.42 * RADSTAND / (v * v)); z = clampf(z, -zg, zg)          # ohne Blaulicht kein Ruck am Lenkrad, wenn die Linie ein Stueck weiter neu gelegt wird
	var tempo := lerpf(2.6, 1.0, clampf(v / 22.0, 0.0, 1.0)); lenk = move_toward(lenk, clampf(z, -LENK_MAX, LENK_MAX), tempo * dt)

func _blinken(i: int) -> void:
	blinker = 0
	var n := linie.n(); var a0 := linie.richtung(i); var i2 := mini(n - 2, i + 14 + int(v * 1.6)); var w := a0.angle_to(linie.richtung(i2))
	if absf(w) > 0.75 and v < 14.0: blinker = 1 if w > 0.0 else -1
	elif absf(_vz - versatz) > 0.5: blinker = 1 if _vz > versatz else -1

## Vorfahrt achten, rechts vor links, Ampeln
func _kreuzung(i: int) -> float:
	var vz := 99.0; var ab: float = stil.ab; var props: Node = _sys("props")
	if props and props.has_method("signal_near"):
		var b := bug(); var am: Dictionary = props.signal_near(Vector3(b.x, y, b.y), Vector3(h.x, 0, h.y), 50.0)
		if not am.is_empty() and int(am.state) != 2 and float(am.dist) > 0.5 and (int(am.state) != 3 or float(am.dist) > v * v / (2.0 * ab)): vz = sqrt(2.0 * ab * 0.8 * maxf(0.0, float(am.dist) - 1.5))
	for q: Array in linie.halt:
		var d := float(q[0]) - s - (BUG - RADSTAND * 0.5)
		if int(q[0]) == _halt_ok or d < -2.0: continue
		if d > 40.0: break
		var rvl: bool = q[1] == "rvl"; vz = minf(vz, sqrt(pow(4.6 if rvl else 1.6, 2.0) + 2.0 * ab * 0.8 * maxf(0.0, d)))
		if d < 2.5:
			if _halt_i != int(q[0]): _halt_i = int(q[0]); steht_bis = 0.15 if rvl else 0.7
			if v < 5.2: steht_bis -= 0.033
			if _quer_frei(int(q[2]), rvl) and steht_bis <= 0.0 or steht_bis < -7.0: _halt_ok = _halt_i; _halt_i = -1; steht_bis = 0.0
			elif not rvl or not _quer_frei(int(q[2]), rvl): vz = minf(vz, sqrt(2.0 * ab * maxf(0.0, d)))
		break
	return vz

## Wo sind quer fahrende Autos gleich? Kreuzt sich das mit dem eigenen Weg, rechtzeitig davor langsamer werden
func _querverkehr(i: int, ab: float) -> float:
	var vz := 99.0; var tempo := maxf(v, 2.5); var n := linie.n(); var m := mitte()
	var r0 := linie.richtung(i); var neben := (m - linie.punkt(s) - Vector2(-r0.y, r0.x) * versatz).limit_length(1.5)          # in der Kurve liegt er oft neben seiner Linie: von dort aus rechnen
	for o: RefCounted in umfeld:
		if float(o.v) < 0.8 or absf(o.p.y - y) > 3.0: continue
		var e := Vector2(o.p.x, o.p.z) - m
		if e.length_squared() > 1300.0 or e.dot(h) < -3.0 or absf(h.dot(o.h)) > 0.86 and absf(e.cross(h)) < 3.0: continue
		var lang: bool = float(o.bug) + float(o.hinten) > 9.0 and wege != null                    # Bus und Sattelzug: ihrem Bogen folgen statt geradeaus rechnen
		var t := 0.3
		while t < (1.3 if sonder else 2.6):
			var k := mini(n - 2, i + int(tempo * t)); var r := linie.richtung(k); var q := linie.punkt(float(k)) + Vector2(-r.y, r.x) * versatz + neben * maxf(0.0, 1.0 - tempo * t / 8.0); var g: Vector2 = Vector2(o.p.x, o.p.z) + o.h * (float(o.v) * t + (float(o.bug) - float(o.heck)) * 0.5)
			var oh: Vector2 = o.h
			if lang:
				var a1: Vector3 = wege._auf(o, float(o.v) * t + 3.5); var a2: Vector3 = wege._auf(o, float(o.v) * t - 3.5); var a3 := Vector2(a1.x - a2.x, a1.z - a2.z)
				if a3.length_squared() > 4.0: oh = a3.normalized(); g = Vector2(a1.x + a2.x, a1.z + a2.z) * 0.5
			if (absf(r.dot(oh)) < 0.88 or absf(oh.dot(o.h)) < 0.985) and _nah(q, r, BUG_L, 1.25, g, oh, (float(o.bug) + float(o.heck)) * 0.5, float(o.breit) * 0.5 + 0.25):
				vz = minf(vz, sqrt(2.0 * ab * 0.9 * maxf(0.0, tempo * t - 2.4))); break
			t += 0.3
	return vz
static func _nah(p1: Vector2, h1: Vector2, l1: float, b1: float, p2: Vector2, h3: Vector2, l2: float, b2: float) -> bool:
	var d := p2 - p1
	for ax: Vector2 in [h1, Vector2(-h1.y, h1.x), h3, Vector2(-h3.y, h3.x)]:
		if absf(d.dot(ax)) > absf(h1.dot(ax)) * l1 + absf(h1.cross(ax)) * b1 + absf(h3.dot(ax)) * l2 + absf(h3.cross(ax)) * b2: return false
	return true

## Kommt jemand auf die Kreuzung zu? Alles, was sich auf Ebene 4/5 bewegt, zaehlt.
func _quer_frei(kn: int, nur_rechts: bool) -> bool:
	var c := Geo.node_pos(kn); var w := get_world_3d(); if w == null: return true
	for o: RefCounted in umfeld: if not _laesst_fahren(Vector2(o.p.x, o.p.z) - c, o.h * float(o.v), nur_rechts): return false
	var qs := PhysicsShapeQueryParameters3D.new(); var k := SphereShape3D.new(); k.radius = 30.0; qs.shape = k; qs.collision_mask = 8 | 16; qs.exclude = [get_rid()]; qs.transform.origin = Vector3(c.x, y, c.y)
	for r: Dictionary in w.direct_space_state.intersect_shape(qs, 24):
		var o := r.collider as Node3D
		if not _laesst_fahren(Vector2(o.global_position.x, o.global_position.z) - c, _vel(o), nur_rechts): return false
	return true
## q = Lage zur Kreuzungsmitte, ve = Fahrt des anderen
func _laesst_fahren(q: Vector2, ve: Vector2, nur_rechts: bool) -> bool:
	if ve.length() < 1.2 or q.length_squared() > 900.0: return true
	var f := ve.normalized()
	if q.length() < 5.0 and f.dot(h) < 0.6: return false
	return not (-q.normalized().dot(f) > 0.75 and absf(h.dot(f)) < 0.75 and q.length() / ve.length() < 3.2 and (not nur_rechts or h.cross(q) > 2.0))

static func _vel(o: Object) -> Vector2:
	if o == null or not is_instance_valid(o): return Vector2.ZERO
	if o is RefCounted: return o.h * float(o.v)
	var w: Vector3 = o.linear_velocity if o is RigidBody3D else o.get_meta("velocity", Vector3.ZERO); return Vector2(w.x, w.z)
func _tempo_von(o: Object) -> float: return _vel(o).dot(linie.richtung(int(s) + 4)) if o else 0.0

func _pruef(q: Vector2, r := 1.04) -> Object:
	r *= DUENN
	var gy: float = netz._y(q.x, q.y); _kugel.radius = r; _q.transform.origin = Vector3(q.x, gy + r + 0.16, q.y)
	for e: Dictionary in get_world_3d().direct_space_state.intersect_shape(_q, 3):
		if e.collider is Node and not (e.collider as Node).is_in_group("polizei_egal"): return e.collider
	if Kram.kreis(q, r): return Kram.FEST
	for o: RefCounted in umfeld:
		var e := q - Vector2(o.p.x, o.p.z); if e.length_squared() > 190.0 or absf(o.p.y - gy) > 3.5: continue
		var vor := e.dot(o.h); var dx := maxf(0.0, maxf(vor - o.bug, -vor - o.heck)); var dy := maxf(0.0, absf(e.cross(o.h)) - o.breit * .5)
		var rr := r + (0.14 if float(o.v) == 0.0 else 0.0); if dx * dx + dy * dy < rr * rr: return o
	return null

## Linie vor dem Wagen abtasten; steht etwas im Weg, seitlich ausweichen (nur wenn der Gegenverkehr es zulaesst)
func _schauen(i: int, weit: float, frei: float) -> void:
	hindernis = null; luft = 99.0
	var start := BUG - RADSTAND * 0.5 + 0.9; var j := start; var n := linie.n(); var alle := umfeld; var nah: Array = []; var m := mitte(); var ra := (weit + 9.0) * (weit + 9.0)
	for o: RefCounted in alle: var e := Vector2(o.p.x, o.p.z) - m; if e.length_squared() < ra and e.dot(h) > -9.0: nah.append(o)          # nur was vor ihm liegt, sonst fragt jede Tastkugel alle Autos ringsum
	umfeld = nah
	while j < weit and i + int(j) < n - 1:
		var o := _pruef(_versetzt(s + j, versatz if j < 7.0 + v * 0.5 else _vz), 1.04 + minf(0.3, linie.k[mini(n - 1, i + int(j))] * 2.4))        # in Kurven schwenkt das Blech nach innen
		if o: hindernis = o; luft = maxf(0.0, j - start - 0.5 + 0.9 - 1.04 + 0.5); break
		j += 1.7 if linie.k[mini(n - 1, i + int(j))] < 0.04 else 0.9
	umfeld = alle
	_frei_t += 0.066; var schlange := _im_verkehr(hindernis) and not sonder
	if schlange and v < 0.6: _stau_t += 0.066
	elif v > 2.0: _stau_t = 0.0
	if hindernis and not schlange and (_vel(hindernis).length() < 0.6 or (sonder and _tempo_von(hindernis) < frei - 4.0)) and not _ist_moped(hindernis) and luft < 26.0:
		var wo := s + luft + start; var o0 := _rechts_jetzt(wo); var links := o0 + _breite(wo) - HALB - 0.02; var rechts := maxf(0.0, _breite(wo) - o0 - HALB + 0.02)          # die Raeder bleiben auf der Fahrbahn
		for c: float in [-0.5, -0.9, 0.5, -1.4, -2.0, -2.7, -3.4]:
			if -c > links or c > rechts: continue
			if _bahn_frei(wo - 5.0, wo + 11.0, c, c < -0.8): _vz = c; _frei_t = 0.0; zaehler.ausweichen += 1; break
	elif _vz != 0.0 and _frei_t > 0.7:
		_frei_t = 0.35
		if _bahn_frei(s - 2.0, s + 14.0 + v, 0.0, false): _vz = 0.0
	versatz = move_toward(versatz, _vz, (0.35 + v * 0.16) * (0.11 if krad else 0.066))

## Gehoert das Hindernis zum fliessenden Verkehr (faehrt also irgendwann weiter)?
func _im_verkehr(o: Object) -> bool:
	if o == null or not is_instance_valid(o): return false
	return o.get("art") != null if o is RefCounted else o.has_meta("wagen")
func _ist_fest(o: Object) -> bool: return o is StaticBody3D or o is Kram.Fest
func _ist_moped(o: Object) -> bool: return o is CollisionObject3D and ((o as CollisionObject3D).collision_layer & 48) != 0
func _versetzt(wo: float, c: float) -> Vector2: var r := linie.richtung(int(wo)); return linie.punkt(wo) + Vector2(-r.y, r.x) * c
func _ue_breite(wo: float) -> float: return maxf(_breite(wo), 2.3) if krad else _breite(wo)          # das Kraftrad ueberholt auf Feldwegen auch ueber den Randstreifen (ob dort etwas steht, prueft _bahn_frei)
func _breite(wo: float) -> float: return linie.breite[clampi(int(wo), 0, linie.n() - 1)]
func _rechts_jetzt(wo: float) -> float:
	var i := clampi(int(wo), 0, linie.n() - 1); var k := linie.id[i]; return Netz._rechts(netz.strasse(linie.ids[k], linie.ids[mini(k + 1, linie.ids.size() - 1)]))
func _bahn_frei(von: float, bis: float, c: float, gegen: bool) -> bool:
	var j := maxf(von, s + 1.0)
	while j < bis and j < linie.n() - 1:
		if _pruef(_versetzt(j, c), 1.0): return false
		j += 1.9
	if gegen:                                       # Gegenverkehr weiter vorn?
		while j < bis + 14.0 + v * 2.4 and j < linie.n() - 1:
			var o := _pruef(_versetzt(j, c), 1.3)
			if o and _vel(o).dot(linie.richtung(int(j))) < -1.0: return false
			j += 3.0
	return true

## Das Moped faehrt gerade neben ihm (Ueberholen abgebrochen, neuer Auftrag): Seite halten, erst zurueckfallen oder ganz vorbei, nie zu ihm hinueberziehen
func _neben(vz: float) -> float:
	var b := Game.ich()
	if v < 3.0 or b == null or not is_instance_valid(b) or not b.is_inside_tree() or b.get("st") == null: return vz
	var q := Vector2(b.global_position.x, b.global_position.z); var rel := q - mitte(); if rel.length_squared() > 30.0: return vz
	var ve := Vector2(b.st.velocity.x, b.st.velocity.z); var vm := ve.length(); var re := rel.dot(Vector2(-h.y, h.x)); var vor := rel.dot(h)
	if vm < 2.0 or ve.dot(h) < 0.6 * vm or absf(vor) > (BUG + HECK) * 0.5 + 2.2 or absf(re) < HALB * 0.7 or absf(re) > DANEBEN + 0.8: return vz
	var r := linie.richtung(int(s)); var c := (q - linie.punkt(s)).dot(Vector2(-r.y, r.x)); var hin := -signf(re); var o0 := _rechts_jetzt(s); var z := clampf(c + hin * DANEBEN, minf(0.0, -(o0 + _breite(s)) + UE_RAND), maxf(0.0, _breite(s) - o0 - UE_RAND))
	if hin > 0.0: versatz = maxf(versatz, z); _vz = maxf(_vz, z)
	else: versatz = minf(versatz, z); _vz = minf(_vz, z)
	_frei_t = -1.0; return vz if vor < -1.0 and vz > vm + 1.5 else minf(vz, maxf(0.0, vm - 3.5))

## Wer ueberholt wird, gibt kein Gas (Paragraf 5 StVO) und laesst den anderen wieder einscheren. Hoechstens 5 s, dann faehrt er normal weiter
var _uh_t := 0.0
func _wird_ueberholt(vz: float, dt: float) -> float:
	var m := mitte(); var re := Vector2(-h.y, h.x)
	for o: RefCounted in umfeld:
		if o.get("vers") == null or float(o.vers) > -0.7 or float(o.v) < 0.8 or absf(o.p.y - y) > 3.0 or (o.h as Vector2).dot(h) < 0.8: continue
		var e := Vector2(o.p.x, o.p.z) - m; var vor := e.dot(h); var q := e.dot(re)
		if vor < -9.0 or vor > 7.5 or q > -0.9 or q < -3.8: continue
		_uh_t += dt; return vz if _uh_t > 5.0 else minf(vz, maxf(0.0, minf(v, float(o.v) - 2.0)))
	_uh_t = maxf(0.0, _uh_t - dt * 0.5); return vz

## Abstand zum Moped: nie naeher als "ab" Meter, sonst eine gute Sekunde
func _abstand() -> float:
	var q: Vector2 = folge.pos; var ve: Vector2 = folge.vel; var rel := q - bug(); var d := rel.length()
	if h.dot(rel) < -1.0: return 99.0
	var r := rel / maxf(d, 0.01); var dicht: bool = bool(folge.get("vorbei", false)) and _ue_pause <= 1.0 and _ue_breite(s) >= UE_BREIT; var soll: float = (minf(4.5, float(folge.get("ab", 7.0))) + v * 0.42) if dicht else float(folge.get("ab", 7.0)) + v * 0.72; var vm := ve.dot(r)          # will er vorbei, faehrt er dichter auf
	if vm < -2.0 and d < 60.0: return clampf((d - 24.0) * 0.35, 0.0, 99.0)                     # kommt entgegen: stehen bleiben und vorbeilassen
	return maxf(0.0, vm + (d - soll) * (0.62 if d > soll else 1.1))

## Ueberholen, davorsetzen, langsamer werden: so stellt man ein Moped, ohne es zu beruehren. Zum Moped bleibt immer mehr als ein halber Meter.
## Rueckgabe: Hoechsttempo, -1 = nicht dabei (normaler Abstand gilt)
func _ueberholen(dt: float) -> float:
	if ueber == 3: return _davor(dt)
	if not bool(folge.get("vorbei", false)) and ueber == 0 or not sonder: ueber = 0; return -1.0
	var q: Vector2 = folge.pos; var ve: Vector2 = folge.vel; var vm := ve.length(); var im := _naechster(q, int(s) - 14, int(s) + 26); var i := int(im); var r := linie.richtung(i); var nn := Vector2(-r.y, r.x); var c := (q - linie.p[i]).dot(nn); var vor := im - s
	var o0 := _rechts_jetzt(im); var hb := _ue_breite(im); var lo := -(o0 + hb) + UE_RAND; var hi := hb - o0 - UE_RAND; _ue_t += dt
	if ueber != 0 and (absf((q - linie.p[i]).dot(r)) > 3.0 or absf(c) > 6.5 or _ue_t > (6.0 if ueber == 1 else 16.0) or vm > 3.0 and ve.dot(r) < 0.4 * vm): ueber = 0; _ue_pause = 2.5; _vz = 0.0; return -1.0
	if ueber == 0:
		if _ue_pause > 0.0 or vm < 2.5 or vor < 3.0 or vor > 10.0 + v * 0.75 or hb < UE_BREIT or ve.dot(r) < 0.85 * vm or v < 2.5: return -1.0
		for j in range(int(s), mini(linie.n() - 1, int(s) + 34), 4): if linie.k[j] > 0.035: return -1.0
		for x: float in [-1.0, 1.0]:
			var z := c + x * DANEBEN
			if z < lo or z > hi or not _bahn_frei(s + 3.0, s + vor + 16.0, z, z < -0.6): continue
			ueber = 1; _ue_seite = x; _ue_t = 0.0; zaehler.ueberholt = int(zaehler.get("ueberholt", 0)) + 1; break
		if ueber == 0: _ue_pause = 0.8; return -1.0
	_frei_t = -1.0
	if ueber == 1:
		_vz = clampf(c + _ue_seite * DANEBEN, lo, hi); var luft_q := absf(c - versatz)
		if luft_q < DANEBEN - 0.36 and vor > -5.8: return maxf(0.0, vm + (vor - 5.6) * 0.8)                   # noch nicht weit genug daneben: dahinter bleiben
		if hindernis and not _ist_moped(hindernis) and luft < 9.0 and vor > 0.0: ueber = 0; _ue_pause = 3.0; return -1.0
		if vor < -7.4: ueber = 2; _ue_t = 0.0; _ue_v = vm + 1.0
		return vm + 6.5
	# davor: Tuer langsam zumachen und gleichmaessig langsamer werden. Kommt das Moped zu nah, haelt er kurz dagegen: es soll bremsen koennen, nicht auffahren
	var spalt := -vor - 3.35; _vz = move_toward(_vz, clampf(c * 0.85, lo, hi), 1.2 * dt)
	if vor > -2.0: ueber = 0; _ue_pause = 3.0; return -1.0
	_ue_v = maxf(0.0, _ue_v - float(stil.get("druck", 1.9)) * dt)
	if spalt < 1.6 + vm * 0.22: return maxf(_ue_v, vm + 0.6)
	return minf(_ue_v, vm + 3.0) if spalt < 16.0 else 0.0

## Faehrt vor dem Moped her: zurueckfallen lassen bis auf gut zehn Meter, dann die Bahn zumachen und langsamer werden
func davor_an() -> void: ueber = 3; _ue_t = 0.0; _ue_v = maxf((folge.vel as Vector2).length() + 1.0, 4.0); zaehler.davor = int(zaehler.get("davor", 0)) + 1
func _davor(dt: float) -> float:
	var ve: Vector2 = folge.vel; var vm := ve.length(); var rel := (folge.pos as Vector2) - mitte(); var hinten := rel.length(); var nn := Vector2(-h.y, h.x); var c := versatz + rel.dot(nn); _ue_t += dt
	if hinten > 60.0 or -rel.dot(h) < 0.5 * hinten or vm > 2.0 and ve.dot(h) < 0.3 * vm or _ue_t > (45.0 if krad else 24.0): ueber = 0; _ue_pause = 1.5 if krad else 4.0; _vz = 0.0; return -1.0
	var spalt := hinten - 3.35; if spalt > 21.0: _ue_v = maxf(vm + 0.5, 2.0)
	if spalt > 13.0: return maxf(2.0, vm - minf(4.5, (spalt - 11.0) * 0.4))
	var zu_ := maxf(0.0, vm - v)                                                  # so schnell kommt er von hinten naeher
	var kv := 99.0; for j in range(int(s), mini(linie.n() - 1, int(s) + 22), 3): kv = minf(kv, sqrt(float(stil.aq) / maxf(linie.k[j], 0.0004)))
	if spalt < 1.0 + zu_ * 0.9 and zu_ > 0.6 or kv < vm - 1.0 and spalt < 12.0:          # er bremst nicht, oder vor einer Kurve muss der Wagen selbst langsamer werden: Bahn frei machen, nie auffahren lassen
		var oa := _rechts_jetzt(s); var ha := _ue_breite(s); var li := -(oa + ha) + UE_RAND; var re := ha - oa - UE_RAND; _vz = move_toward(_vz, re if absf(re - c) >= absf(li - c) else li, 3.4 * dt); return vm + 3.0
	if absf(linie.k[clampi(int(s) + 4, 0, linie.n() - 1)]) < 0.03 and absf(rel.dot(nn)) < 3.5: var o0 := _rechts_jetzt(s); var hb := _ue_breite(s); _vz = move_toward(_vz, clampf(c * (1.0 if krad else 0.85), -(o0 + hb) + UE_RAND, hb - o0 - UE_RAND), (2.2 if krad else 1.1) * dt)
	_ue_v = maxf(0.0, _ue_v - minf(1.3, float(stil.get("druck", 1.9))) * dt)
	return maxf(_ue_v, vm + 0.8 + minf(2.0, zu_)) if spalt < 1.8 + vm * 0.25 + zu_ * 0.6 + zu_ * zu_ * 0.16 else minf(_ue_v, vm + 2.5)

# ---------------------------------------------------------------- Quer stellen (Sperre)
## Mit der Handbremse in die Sperre rutschen: von hier nach m1, am Ende zeigt er nach h1. false = dort ist kein Platz
func quer_an(m1: Vector2, h1: Vector2) -> bool:
	for x: float in [-1.45, 0.0, 1.45]:
		var o := _pruef(m1 + h1 * x, 0.92); if o and not _ist_moped(o): return false
	if _drin(m1 - h1 * RADSTAND * 0.5, h1, 0.0) or _daneben(m1 - h1 * RADSTAND * 0.5, h1) > 0.02: return false
	var m := mitte(); var d := m.distance_to(m1); if absf(h.angle_to(h1)) > PI * 0.5 and absf(h.angle_to(-h1)) < PI * 0.5: h1 = -h1
	var bahn := {m0 = m, mc = m + h * minf(d * 0.6, 9.0), m1 = m1, w = h.angle_to(h1), h0 = h, t = 0.0, T = clampf(2.0 * d / maxf(v, 3.5), 0.9, 2.6)}; if not _bahn_ok(bahn): return false
	quer = bahn; ueber = 0; versatz = 0.0; _vz = 0.0; wendet = 0; rueck = 0.0; return true
## Lage auf der Handbremsbahn bei u = 0..1: [Mitte, Richtung]
static func _bahn(b: Dictionary, u: float) -> Array:
	var e := 1.0 - (1.0 - u) * (1.0 - u); return [(b.m0 as Vector2).lerp(b.mc, e).lerp((b.mc as Vector2).lerp(b.m1, e), e), (b.h0 as Vector2).rotated(float(b.w) * smoothstep(0.08, 0.92, u))]
## Bleiben dabei alle Raeder auf der Fahrbahn?
func _bahn_ok(b: Dictionary) -> bool:
	for i in range(1, 11): var l := _bahn(b, i * 0.1); if _daneben((l[0] as Vector2) - (l[1] as Vector2) * RADSTAND * 0.5, l[1]) > 0.02: return false
	return true
func _quer_takt(dt: float) -> void:
	var u0 := float(quer.t) / float(quer.T); var u := minf(1.0, u0 + dt / float(quer.T)); var e := 1.0 - (1.0 - u) * (1.0 - u); var m: Vector2 = (quer.m0 as Vector2).lerp(quer.mc, e).lerp((quer.mc as Vector2).lerp(quer.m1, e), e); var hn: Vector2 = (quer.h0 as Vector2).rotated(float(quer.w) * smoothstep(0.08, 0.92, u)); var pn := m - hn * (RADSTAND * 0.5)
	if _moped_im_weg(pn, hn): v = 0.0; schlupf = 0.0; return                    # erst durchlassen
	if _wand(pn, hn, 0.0):                                                        # passt doch nicht: hier stehen bleiben
		var w0: bool = quer.has("wende"); quer = {}; steht_quer = not w0; v = 0.0; a = 0.0; gier = 0.0; aq = 0.0; schlupf = 0.0
		if w0: s = _aufspringen(); _t_plan = 0.0
		return
	quer.t = float(quer.t) + dt; var weg_l := m.distance_to(mitte()); v = weg_l / maxf(dt, 0.001); a = -4.0; gier = h.angle_to(hn) / maxf(dt, 0.001); aq = v * gier * 0.4; schlupf = 0.9 if u < 0.93 and v > 1.0 else 0.0; bremse = 1.0; gas = 0.0
	lenk = move_toward(lenk, clampf(-float(quer.w), -0.5, 0.5) if u > 0.3 else clampf(float(quer.w), -0.5, 0.5), 3.0 * dt); p = pn; h = hn
	if u >= 1.0:
		var wende: bool = quer.has("wende"); quer = {}; steht_quer = not wende; v = 1.2 if wende else 0.0; a = 0.0; gier = 0.0; aq = 0.0
		if wende: s = _aufspringen(); _t_plan = 0.0
func loesen() -> void: steht_quer = false; quer = {}; fest = 0.0

# ---------------------------------------------------------------- Wenden und Zuruecksetzen
func _wenden_an(_r: Vector2) -> void:
	if wendet != 0 or sonder and _handbremse(): return
	var i := clampi(int(s), 0, linie.n() - 2); var r := linie.richtung(i + 3); var o := _rechts_jetzt(float(i)); _w_n = Vector2(-r.y, r.x)
	_w_basis = linie.p[i] - _w_n * o; _w_b = _breite(float(i)) + 0.75; _w_seite = 1.0 if h.cross(_w_basis - p) > 0.0 else -1.0
	wendet = 1; _w_t = 0.0; _w_wechsel = 0; _w_weg = 0.0; _w_leer = 0; versatz = 0.0; _vz = 0.0; zaehler.wenden += 1

## Handbremswende: aus der Fahrt, wenn die Strasse breit genug ist. Der Wagen schiebt noch ein Stueck weiter und dreht sich dabei auf die andere Spur
func _handbremse() -> bool:
	if krad or v < 4.2 or fern or _grip() < 0.6 or not quer.is_empty(): return false
	var m := mitte(); var d := clampf(v * v / 13.0, 1.6, 6.5); var o := m + h * d; var i := int(_naechster(o, 0, mini(linie.n() - 1, int(s) + 40))); var r := linie.richtung(i); var ziel := linie.p[i]
	if h.dot(r) > -0.75 or ziel.distance_to(o) > 4.2 or _breite(i) < 2.45: return false
	var mi := (o + ziel) * 0.5
	if _pruef(mi, 2.25) or _pruef(ziel, 1.2) or _moped_kommt(mi): return false
	var w := h.angle_to(r); if absf(w) > 2.6: w = absf(w) * (1.0 if h.cross(ziel - m) >= 0.0 else -1.0)
	var bahn := {m0 = m, mc = o, m1 = ziel, w = w, h0 = h, h1 = r, t = 0.0, T = clampf(1.0 + d * 0.16, 1.25, 2.0), wende = true}; if not _bahn_ok(bahn): return false
	quer = bahn; ueber = 0; versatz = 0.0; _vz = 0.0; wendet = 0; rueck = 0.0; zaehler.handbremse = int(zaehler.get("handbremse", 0)) + 1; return true

## Ist das Moped in den naechsten anderthalb Sekunden dort? Dann bleibt der Wagen lieber stehen und laesst es vorbei
func _moped_kommt(wo: Vector2, ab_tempo := 0.0) -> bool:
	var b := Game.ich(); if b == null or not is_instance_valid(b) or b.get("st") == null: return false
	var q := Vector2(b.global_position.x, b.global_position.z); var ve := Vector2(b.st.velocity.x, b.st.velocity.z); if ve.length() < ab_tempo: return false
	var t := clampf((wo - q).dot(ve) / maxf(ve.length_squared(), 0.5), 0.0, 1.8); return (q + ve * t).distance_to(wo) < 5.0

func _wenden(dt: float) -> void:
	_w_t += dt; s = _naechster(mitte(), 0, mini(linie.n() - 1, int(s) + 25)); var r := linie.richtung(int(s) + 3); var w := h.angle_to(r)
	if absf(w) < (0.75 if sonder else 0.42) and wendet == 1 or _w_t > 40.0: wendet = 0; return
	if sonder and _moped_kommt(mitte() + h * minf(absf(v) * 0.5 + 2.0, 7.0), 2.5): _wunsch = 0.0; lenk = move_toward(lenk, 0.0 if absf(v) > 4.5 else lenk, 3.2 * dt); return          # erst vorbeilassen, dann drehen
	if _w_t < 20.0:                                                               # rollt gerade ein Auto heran, wartet er, bis es steht oder vorbei ist
		for o: RefCounted in umfeld:
			if float(o.v) > 0.6 and absf(o.p.y - y) < 3.0 and (Vector2(o.p.x, o.p.z) + o.h * (float(o.bug) + float(o.v) * 0.6)).distance_to(mitte()) < 4.2 and absf(v) < 3.0: _wunsch = 0.0; return
	if wendet == 1 and v > 3.2 and absf(w) > 1.2:                                # noch zu schnell: erst auf der eigenen Spur bremsen, dann einschlagen
		var i := int(s); var li := linie.richtung(i); var rr := -li; var nn := Vector2(-rr.y, rr.x); var spur := linie.punkt(s) + nn * (2.0 * _rechts_jetzt(s)); var ab_s := (mitte() - spur).dot(nn)
		_wunsch = 1.5; _lenken_auf(atan(-RADSTAND * _kruemmung(s)) + 1.25 * h.angle_to(rr) - clampf(atan(2.1 * ab_s / (v + 2.2)), -0.6, 0.6), dt); return
	# Dreizuegewende: Kein Rad verlaesst die Fahrbahn. Vorausgerechnet wird bis dorthin, wo er steht, wenn er jetzt bremst. Dazu echte Hindernisse
	var dir := float(wendet); var vorn := p + h * (BUG if wendet == 1 else -HECK); var fahrt := h * dir; var stopp := false
	var br := 0.10 + v * v / 8.0 + absf(v) * 0.05; var h2 := h.rotated(dir * br * tan(lenk) / RADSTAND); var p2 := p + (h + h2) * 0.5 * dir * br; var e2 := _daneben(p2, h2); if e2 > 0.0 and e2 > _daneben(p, h) + 0.01: stopp = true
	if not stopp and (_drin(p2 + h2 * dir * (0.35 if _klemm_t < 4.5 else 0.12), h2, 0.0, _luft_weg()) if _w_leer > 2 or _klemm_t > 4.5 else _pruef(vorn + fahrt * (0.75 + maxf(0.0, absf(v) - 1.6) * 0.42), 0.8) != null or _drin(p2 + h2 * dir * 0.3, h2, 0.0)): stopp = true          # auch die Ecken bleiben 30 cm weg. Klemmt er zwischen zwei Sachen, zaehlt das Blech genau
	_w_weg += absf(v) * dt
	if wendet == -1 and (_w_weg > 5.6 or absf(w) < 0.95 and _w_weg > 1.6): stopp = true                      # beim Zuruecksetzen reicht ein kurzes Stueck
	var z := _w_seite * LENK_MAX * dir
	if absf(w) < 1.4 and wendet == 1: z = clampf(w * 1.3, -LENK_MAX, LENK_MAX)
	lenk = move_toward(lenk, z, (3.2 if sonder else 1.7) * dt)
	if stopp or _w_wechsel == 1:
		_wunsch = 0.0; _w_wechsel = 1
		if absf(v) < (0.5 if sonder else 0.15):
			_w_leer = _w_leer + 1 if _w_weg < 0.4 else 0; wendet = -wendet; _w_wechsel = 0; _w_weg = 0.0
			if _w_leer > 9: wendet = 0; _w_leer = 0; fest += 5.0; zu = true                                  # hier geht es nicht: anderer Weg
	else: _wunsch = (4.4 if sonder else 2.6) * dir if wendet == 1 else (-3.6 if sonder else -2.1)

## Ist noch ein Auto dicht vor ihm, das quer oder entgegen will?
func _wer_quert() -> bool:
	var m := mitte() + h * BUG_L
	for o: RefCounted in umfeld: var e := Vector2(o.p.x, o.p.z) - m; if e.length_squared() < 110.0 and e.dot(h) > -2.0 and (o.h as Vector2).dot(h) < 0.6 and absf(o.p.y - y) < 3.0 and o.get("art") != null: return true
	return false
func _streift_nase() -> bool:
	var m := mitte()
	for o: RefCounted in umfeld:
		if float(o.v) < 0.6 or absf(o.p.y - y) > 3.0 or absf((o.h as Vector2).dot(h)) > 0.9: continue
		var g: Vector2 = Vector2(o.p.x, o.p.z) + o.h * ((float(o.bug) - float(o.heck)) * 0.5); if (g - m).length_squared() > 150.0 or (g - m).dot(h) < 0.0: continue
		for t: float in [0.3, 0.7, 1.1, 1.5]:
			if _nah(m, h, BUG_L, HALB + 0.06, g + o.h * (float(o.v) * t), o.h, (float(o.bug) + float(o.heck)) * 0.5, float(o.breit) * 0.5 + 0.06): return true
	return false
func _platz_hinten() -> bool: return _pruef(p - h * (HECK + 1.6), 0.9) == null
func _rueckwaerts(dt: float) -> void:
	rueck -= dt; _wunsch = -1.9; lenk = move_toward(lenk, clampf(-h.angle_to(linie.richtung(int(s) + 3)), -0.3, 0.3), dt)
	if not _platz_hinten(): rueck = 0.0
	if _nur_platz: return
	if rueck <= 0.0: _wunsch = 0.0; _vz = 0.0 if _versuche % 2 == 1 or _nur_platz else -1.6; _nur_platz = false

# ================================================================ Fahrphysik
func _fahren(dt: float) -> void:
	# Motor/Bremse: Leistung begrenzt, Ruck begrenzt
	var ag: float = minf(stil.ag, LEISTUNG / maxf(absf(v), 5.0)); var grip := _grip(); var fehl := _wunsch - v; var az := clampf(fehl * 2.4, -float(stil.ab) * 1.12, ag)
	if _wunsch <= 0.05 and v > 0.0 and v < 1.2: az = -1.6 if wendet == 0 or not sonder else -5.0
	elif sonder and wendet != 0 and signf(fehl) == signf(_wunsch): az = signf(_wunsch) * 4.2
	if v > 0.0 and hindernis and _ist_moped(hindernis) and luft < 1.5 + v * v / 11.0: az = -8.6 * grip                    # Notbremsung
	if v < -0.3 and _wunsch > v + 0.2: az = maxf(az, minf(6.5, fehl * 3.0))                                # bremst beim Zuruecksetzen so kraeftig wie vorwaerts
	a = move_toward(a, az, (26.0 if az < a or v < 0.0 else 9.0) * dt)
	var alt := v; v += a * dt
	if _wunsch == 0.0 and absf(v) < 0.12: v = 0.0; a = 0.0
	elif alt != 0.0 and signf(alt) != signf(v) and _wunsch * v <= 0.0: v = 0.0; a = 0.0         # Bremsen haelt an, es schiebt nie rueckwaerts
	gas = clampf(a / 3.0, 0.0, 1.0); bremse = clampf(-a * signf(v if v != 0.0 else 1.0) / 6.0, 0.0, 1.0) if a * v < 0.0 else (0.3 if v == 0.0 else 0.0)
	# Quer: Reifen koennen nur begrenzt; darueber schiebt er ueber die Vorderraeder
	var g := v * tan(lenk) / RADSTAND; var gr := 8.3 * grip; var qa := v * g; schlupf = 0.0
	if absf(qa) > gr: schlupf = clampf(absf(qa) / gr - 1.0, 0.0, 1.0); g *= gr / absf(qa)
	gier = lerpf(gier, g, 1.0 - exp(-dt * 13.0)); aq = v * gier
	var hn := h.rotated(gier * dt).normalized(); var pn := p + hn * v * dt
	if v != 0.0:                                                    # letzte Sicherung: kein Rad weiter von der Strasse herunter
		var e := _daneben(pn, hn)
		if e > 0.0:
			var vorher := maxf(0.0, _daneben(p, h)); e = _daneben(pn, hn)
			if e > vorher - 0.4 * dt:                                # am Bordstein entlang: nur der Teil der Fahrt, der hinausfuehrt, faellt weg
				var rest_s := (0.8 + 1.1 * absf(v)) * dt
				for _i in 3:
					var schub := minf(e + 0.01, rest_s); if schub <= 0.0005: break
					var p3 := pn + _hin * schub; var e3 := _daneben(p3, hn); if e3 >= e: break
					pn = p3; e = e3; rest_s -= schub
					if e <= 0.0: break
				v = move_toward(v, 0.0, 4.0 * dt); if absf(v) < 0.6: _eck_t = 0.6
				if e > vorher + 0.002 and e > 0.03:
					if absf(v) > 4.5: hn = h; v = move_toward(v, 0.0, 14.0 * dt)
					else:
						pn = p; hn = h; v = 0.0; a = 0.0; gier = 0.0; zaehler.rand = int(zaehler.get("rand", 0)) + 1
						if wendet != 0: _w_wechsel = 1
						else: _eck_t = 0.6; fest += 0.5
	if v != 0.0 and _moped_im_weg(pn, hn):
		var seit := (_moped_q - pn).cross(hn) * -1.0; var laengs := (_moped_q - pn).dot(hn)      # seit > 0: Moped rechts
		if absf(seit) > HALB + 0.12 and laengs < BUG + 0.3 and laengs > -HECK - 0.4 and v > 1.0:
			var rn := Vector2(-hn.y, hn.x); if _pruef(pn + hn * RADSTAND * 0.5 - rn * signf(seit) * 0.35, 0.95) == null: pn -= rn * signf(seit) * minf(1.9 * dt, HALB + 0.58 - absf(seit))
			v = maxf(0.0, v - 7.0 * dt)      # nebeneinander: Platz machen und bremsen
		else: v = 0.0; a = 0.0; gier = 0.0; zaehler.beruehrt += 1; pn = p; hn = h
	if v != 0.0 and _wand(pn, hn):                                  # Mauer oder Auto: nicht hindurch. Aufsetzen, anhalten, zuruecksetzen
		var q := Vector2(-h.y, h.x) * 0.03; var weg := false
		if linie and wendet == 0 and rueck <= 0.0 and absf(h.angle_to(linie.richtung(int(s)))) < 0.4: for x: Vector2 in [q, -q]: if not _wand(p + h * v * dt * 0.5 + x, h): pn = p + h * v * dt * 0.5 + x; hn = h; v *= 1.0 - minf(1.0, 5.0 * dt); weg = true; break      # streift nur: entlangrutschen
		if not weg:
			zaehler.angeeckt = int(zaehler.get("angeeckt", 0)) + 1; pn = p; hn = h; v = 0.0; a = 0.0; gier = 0.0; _eck_t = 0.6 if _woran == 1 else 0.0
			if wendet != 0: _w_wechsel = 1
			else: fest += 0.5
	var sw := lerpf(schwimm, clampf(gier * 0.30, -0.26, 0.26) * smoothstep(3.6, 7.0, absf(aq)) if sonder else 0.0, 1.0 - exp(-dt * 6.0))
	if absf(sw - schwimm) < 0.0004 or v != 0.0 and _wn < _frei_bis or not _drin(pn, hn, sw, _luft_weg()) or _drin(pn, hn, schwimm, _luft_weg()): schwimm = sw          # auch das Heck dreht er nicht in eine Mauer
	if absf(schwimm) > 0.07: schlupf = maxf(schlupf, (absf(schwimm) - 0.07) * 2.2)
	p = pn; h = hn; rad_dreh = fposmod(rad_dreh + v * dt / 0.33, TAU)
	# Aufbau: Wanken, Nicken
	_rollv += ((aq * 0.0098 - _roll) * 92.0 - _rollv * 8.5) * dt; _roll += _rollv * dt
	_nickv += ((a * 0.0068 - _nick) * 80.0 - _nickv * 8.0) * dt; _nick += _nickv * dt

## Steckt das Blech an dieser Stelle in einer Mauer oder einem Auto? Streift es jetzt schon irgendwo (steht zu dicht), zaehlt nur noch ein kleinerer Kern: So kommt er wieder frei, faehrt aber nie hindurch.
## Billig gemacht: ist es drei Takte weiter vorn frei, ist es bis dahin auch frei. Beim Rangieren nicht: Da faehrt er in drei Takten viel weiter, als er zu Beginn dachte (rutschte 3 cm in die Mauer).
const RINGE := [0.02, 0.05, 0.1, 0.15, 0.22, 0.32, 0.45]
var _kasten: BoxShape3D; var _innen := {}; var _neig := 0.0; var _kq := PhysicsShapeQueryParameters3D.new(); var _frei_jetzt := true; var _wn := 0; var _frei_bis := 0
func _wand(pn: Vector2, hn: Vector2, dreh := schwimm) -> bool:
	_wn += 1
	if _wn < _frei_bis: return false
	var g := _luft_weg()
	if not _drin(pn + hn * (v * 0.06), hn.rotated(clampf(gier, -3.5, 3.5) * 0.06), dreh, g, 0.0) and not _drin(pn, hn, dreh, g, 0.0): _frei_bis = _wn + (3 if absf(v) > 2.5 else 1); _frei_jetzt = true; _ring = 0.0; return false
	if not _drin(p, h, dreh, g, 0.0): _ring = 0.0; return _drin(pn, hn, dreh, g, 0.0)
	for k: float in RINGE:                                        # streift schon: tiefer hinein geht es nicht, heraus immer
		if _ring > 0.0 and k > _ring + 0.001: break               # tiefer als beim ersten Streifen. Ohne diese Grenze rutscht er beim Druecken Ring um Ring in die Wand
		if k > g and not _drin(p, h, dreh, k, k - g): _ring = k; return _drin(pn, hn, dreh, k, k - g)
	if _ring <= 0.0 or pn == p: return false
	return _drin(p + (pn - p).normalized() * 0.4, h.rotated(clampf(h.angle_to(hn) * 10.0, -0.3, 0.3)), dreh, _ring, maxf(0.0, _ring - g))          # nur in die Richtung, in der es wieder frei wird
var _ring := 0.0; var _quer_n := 0
## Will er weg und kommt nicht vom Fleck (zwischen zwei Zaeunen verkeilt), rangiert er nach 4,5 s auf den Zentimeter genau statt mit Sicherheitsrand. Das Blech bleibt dabei draussen (bis 0.2.1 durfte es 10 cm in den Zaun). Geht es gar nicht, holt ihn police.gd _pflegen weg, sobald keiner hinsieht
var _klemm_t := 0.0; var _klemm_p := Vector2.ZERO
func _luft_weg() -> float: return 0.0
func _klemmt(dt: float) -> void:
	if p.distance_squared_to(_klemm_p) > (6.0 if _klemm_t > 4.5 else 0.8): _klemm_p = p; _klemm_t = 0.0
	elif sonder and (wendet != 0 or rueck > 0.0 or _wunsch > 1.0): _klemm_t += dt
func _steckt() -> bool: return _drin(p, h, 0.0)
func _drin(q: Vector2, r: Vector2, dreh: float, weniger := 0.0, autos := 0.0) -> bool:          ## weniger = so viel schmaler gegen Festes, autos = gegen Autos
	if _kasten == null:
		_kasten = BoxShape3D.new(); _kasten.size = Vector3(HALB * 2.0 - 0.08, 1.04, BUG + HECK - 0.06)
		for k: float in RINGE: var b := BoxShape3D.new(); b.size = Vector3(maxf(0.1, _kasten.size.x - 2.0 * k), 1.04, _kasten.size.z - 2.0 * k); _innen[k] = b
		_kq.collision_mask = 2
	if absf(dreh) > 0.03: var mm := q + r * (RADSTAND * 0.5); r = r.rotated(dreh); q = mm - r * (RADSTAND * 0.5)          # im Drift steht das Blech schraeg zur Fahrtrichtung
	var m := q + r * ((BUG - HECK) * 0.5); _kq.shape = _kasten if weniger <= 0.0 else _innen[weniger]; _kq.transform = Transform3D(Basis(Vector3.UP, atan2(-r.x, -r.y)) * Basis(Vector3.RIGHT, _neig * r.dot(h)), Vector3(m.x, minf(y, _hub) + 0.93, m.y))          # am Hang steht das Blech schraeg, sonst uebersieht er niedrige Sockel
	if Kram.blech(m, r, (BUG + HECK) * 0.5 - 0.03 - weniger, maxf(0.05, HALB - 0.04 - weniger)) or not get_world_3d().direct_space_state.intersect_shape(_kq, 1).is_empty(): _woran = 1; return true
	_woran = 2
	for o: RefCounted in umfeld:
		var gleich := clampf(float(o.v) * 0.13, 0.0, 1.6) * 0.5          # wo er in einer Achtelsekunde ist, gehoert schon ihm (weit weg rueckt der Verkehr in Stufen vor)
		var c: Vector2 = Vector2(o.p.x, o.p.z) + o.h * ((float(o.bug) - float(o.heck)) * 0.5 + gleich); var weit := (BUG + HECK + float(o.bug) + float(o.heck)) * 0.5 + 1.0          # ein Bus ist 12 m lang
		if c.distance_squared_to(m) < weit * weit and absf(o.p.y - y) < 2.5 and _nah(m, r, (BUG + HECK) * 0.5 - 0.02 - autos, maxf(0.05, HALB - 0.02 - autos), c, o.h, (float(o.bug) + float(o.heck)) * 0.5 - 0.02 + gleich, float(o.breit) * 0.5 - 0.02): return true
	return false

var _moped_q := Vector2.ZERO
## Letzte Sicherung: Der Wagen bewegt sich nie in das Moped oder den Fahrer hinein.
func _moped_im_weg(pn: Vector2, hn: Vector2) -> bool: return _im_weg(Game.player, pn, hn) or Game.zu_fuss() and _im_weg(Game.ich(), pn, hn) or not menschen.is_empty() and _mensch_im_weg(pn, hn)
var menschen: Array[Vector2] = []             ## Mitspieler zu Fuss in der Naehe (police.gd _umfeld)
func _mensch_im_weg(pn: Vector2, hn: Vector2) -> bool:
	for q in menschen:
		var rel := q - pn; var l := rel.dot(hn); if l > BUG + .9 or l < -HECK - .6 or absf(rel.dot(Vector2(-hn.y, hn.x))) > HALB + .35: continue
		var alt := q - p; if alt.length() > rel.length() or signf(v) * alt.dot(h) > 0.0: _moped_q = q; return true
	return false
func _im_weg(b: Node3D, pn: Vector2, hn: Vector2) -> bool:
	if b == null or not is_instance_valid(b) or not b.is_inside_tree(): return false
	var q := Vector2(b.global_position.x, b.global_position.z); _moped_q = q
	if q.distance_squared_to(pn) > 49.0 or absf(b.global_position.y - y) > 3.0: return false
	var rel := q - pn; var l := rel.dot(hn); var c := rel.dot(Vector2(-hn.y, hn.x)); var rand := 0.95
	if l > BUG + rand or l < -HECK - rand or absf(c) > HALB + 0.55: return false
	var alt := q - p; return alt.length() > rel.length() or signf(v) * alt.dot(h) > 0.0                        # nur beim Hinfahren, wegfahren darf er

func _stellen(dt: float) -> void:
	var m := mitte(); var r := Vector2(-h.y, h.x); var va := m + h * RADSTAND * 0.5; var ha := m - h * RADSTAND * 0.5; var w := [va - r * SPUR, va + r * SPUR, ha - r * SPUR, ha + r * SPUR]
	if fern: var q := netz._y(m.x, m.y); for k in 4: rad_y[k] = q
	else:
		_t_rad -= dt
		if (_weit or _halb) and _t_rad <= 0.0 or dt <= 0.0: _t_rad = 0.05; for k in 4: rad_y[k] = netz.hoehe(w[k], _hub)      # weiter weg: Bodenhoehe seltener abtasten
		elif not _weit and not _halb:                              # nah: je Bild eine Achse, die andere rollt mit der Steigung weiter
			_achse = 2 - _achse; var st: float = (rad_y[0] + rad_y[1] - rad_y[2] - rad_y[3]) * 0.5 / RADSTAND * v * dt
			for k in 4: rad_y[k] = netz.hoehe(w[k], _hub) if k == _achse or k == _achse + 1 else rad_y[k] + st
	var mh: float = (rad_y[0] + rad_y[1] + rad_y[2] + rad_y[3]) * 0.25
	if dt <= 0.0 or fern or dt > 0.06 or not absf(mh - _hub) <= 0.8: _hub = mh; _hubv = 0.0      # grosse Schritte (weit weg) wuerden die Federung aufschaukeln
	else: _hubv += ((mh - _hub) * 190.0 - _hubv * 17.0) * dt; _hub += _hubv * dt + (mh - y) * 0.72; y = mh
	y = mh
	var laengs := atan2((rad_y[0] + rad_y[1]) * 0.5 - (rad_y[2] + rad_y[3]) * 0.5, RADSTAND); var quer := atan2((rad_y[0] + rad_y[2]) * 0.5 - (rad_y[1] + rad_y[3]) * 0.5, SPUR * 2.0) if not krad else 0.0
	_neig = laengs
	var hb := h.rotated(schwimm) if schwimm != 0.0 else h; var b := Basis(Vector3.UP, atan2(-hb.x, -hb.y)) * Basis(Vector3.RIGHT, laengs + _nick) * Basis(Vector3.BACK, -quer + (_roll if not krad else 0.0))
	global_transform = Transform3D(b, Vector3(m.x, _hub, m.y)); set_meta("velocity", Vector3(h.x, 0, h.y) * v)

func _sys(n: String) -> Node: return Game.world.sys.get(n) if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
