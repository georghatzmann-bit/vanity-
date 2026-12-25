extends RefCounted
## Ein Mensch an der Tastatur: faehrt eine Linie ab und drueckt dabei nur Tasten (0 oder 1, Lenken -1 / 0 / 1), 60 Entscheidungen je Sekunde, REAKTION Sekunden zu spaet.
## Er zielt auf einen Punkt auf der Linie voraus, sieht, wie schnell es sich gerade dreht, und hat im Gefuehl, wie lange es nach dem Loslassen noch weiterzieht (AUSLAUF, seit der ruhigen Lenkung von 0.2.2).
## Ruhige Hand (0.2.2, vorher zappelte er mit 20 bis 60 Tippern je 100 m): Er drueckt erst, wenn es sichtbar nicht passt (totzone), haelt dann, bis es passt, mindestens HALTEN Sekunden, und wartet danach PAUSE Sekunden. Mehr kann er nicht.
##   var f = preload("res://dev/fahrer_tastatur.gd").new(); f.linie(punkte)             PackedVector2Array oder PackedVector3Array (x, z), Abstand egal
##   je Physik-Takt: bike.drive = f.tick(1.0 / 60.0, bike)                              Rueckgabe {gas, bremse, lenk}; f.fertig = Ziel erreicht
##   danach: f.mittel(), f.groesste (m neben der Linie), f.weg (m), f.anschlaege (Tastendruecke Lenken), f.wo (Vector2 der groessten Abweichung)
##   Tasten statt drive: f.druecken(f.tick(...)) schickt echte Aktionen (gas, bremse, links, rechts) an Input; f.loslassen() am Ende
const REAKTION := 0.20
const HALTEN := 0.10
const PAUSE := 0.10
const AUSLAUF := 0.34                            ## s: so lange dreht es nach dem Loslassen in Gedanken voll weiter (hat er im Gefuehl)
var tempo := 45.0; var tempo_min := 12.0         ## km/h: Wunschtempo auf der Geraden, langsamstes Tempo in engen Kurven
var kurvenlust := 3.8                            ## m/s²: so viel Querbeschleunigung traut er sich
var voraus := 0.88                               ## s: so weit schaut er voraus (plus 2,2 m)
var totzone := 0.07                              ## rad: kleinere Fehler laesst er stehen
var p := PackedVector2Array(); var s := PackedFloat32Array(); var vmax := PackedFloat32Array()
var k := 0; var fertig := false; var weg := 0.0; var groesste := 0.0; var wo := Vector2.ZERO; var anschlaege := 0; var zeit := 0.0
var werte := PackedFloat32Array()                ## Abweichung je Takt (m, + = rechts der Linie)
var _alt: Array = []; var _taste: Array = []; var _seit := 0.0; var _lenk := 0; var _summe := 0.0; var _n := 0; var _letzter := Vector2.INF

## Linie auf gleiche Abstaende (1 m) bringen und Kurventempo ausrechnen
func linie(punkte: Variant) -> void:
	var q := PackedVector2Array(); for x in punkte: var v := Vector2(x.x, x.z) if x is Vector3 else x as Vector2; if q.is_empty() or q[-1].distance_to(v) > 0.05: q.append(v)
	p.clear(); var rest := 0.0; p.append(q[0])
	for i in q.size() - 1:
		var d := q[i].distance_to(q[i + 1]); var t := 1.0 - rest
		while t <= d: p.append(q[i].lerp(q[i + 1], t / d)); t += 1.0
		rest = d - (t - 1.0)
	var n := p.size(); vmax.resize(n); k = 0; fertig = false; weg = 0.0; groesste = 0.0; anschlaege = 0; zeit = 0.0; werte.clear(); _alt.clear(); _taste.clear(); _lenk = 0; _summe = 0.0; _n = 0; _letzter = Vector2.INF
	for i in n:
		var a := p[maxi(i - 4, 0)]; var m := p[i]; var b := p[mini(i + 4, n - 1)]; var w := absf((m - a).angle_to(b - m)); var r := 4.0 / maxf(w, 0.001)
		vmax[i] = clampf(sqrt(kurvenlust * r), tempo_min / 3.6, tempo / 3.6)
	vmax[n - 1] = 0.0
	for i in range(n - 2, -1, -1): vmax[i] = minf(vmax[i], sqrt(vmax[i + 1] * vmax[i + 1] + 2.0 * 2.6))      # rechtzeitig bremsen
func start() -> Vector2: return p[0]
func richtung() -> Vector2: return (p[mini(5, p.size() - 1)] - p[0]).normalized()

func tick(dt: float, bike: Object) -> Dictionary:
	var x: Vector3 = bike.global_position; var v: Vector3 = bike.linear_velocity; var bl: Vector3 = -bike.global_transform.basis.z
	zeit += dt; _messen(Vector2(x.x, x.z)); _alt.append([Vector2(x.x, x.z), Vector2(v.x, v.z), atan2(bl.x, -bl.z), -bike.angular_velocity.y])
	var h := maxi(1, roundi(REAKTION / dt)); if _alt.size() > h + 1: _alt.pop_front()
	var o: Array = _alt[0]; var tempo_ist: float = (o[1] as Vector2).length()
	# Bild von vor 0,15 s: Wohin zeigt die Nase, wo ist der Zielpunkt
	var i := k; var z := p[mini(i + roundi(2.2 + tempo_ist * voraus), p.size() - 1)]; var kommt := 0.0
	var dreh: float = o[3]; for j in _taste.size(): dreh += _taste[j] * dt * minf(9.0 / maxf(tempo_ist, 1.0), 1.3) * 1.6          # was er schon gedrueckt hat, wirkt erst noch
	kommt = float(o[3]) * REAKTION * 0.5 + dreh * (REAKTION * 0.5 + AUSLAUF)
	var soll := (z - (o[0] as Vector2) - (o[1] as Vector2) * REAKTION); var fehler := wrapf(atan2(soll.x, -soll.y) - (o[2] + kommt), -PI, PI)
	var nun := _lenk; _seit += dt
	if _lenk == 0:
		if absf(fehler) > totzone and _seit > PAUSE: nun = int(signf(fehler))
	elif _seit > HALTEN and fehler * _lenk < 0.015: nun = 0
	if nun != _lenk: _seit = 0.0; if nun != 0: anschlaege += 1
	_lenk = nun; _taste.append(float(nun)); if _taste.size() > roundi(REAKTION / dt): _taste.pop_front()
	var ziel := vmax[mini(k + int(tempo_ist * 0.45), vmax.size() - 1)]; var zieht := clampf((tempo_ist - (_alt[mini(6, _alt.size() - 1)][1] as Vector2).length()) / (-6.0 * dt), 0.0, 12.0) if _alt.size() > 7 else 0.0      # so stark geht es gerade vorwaerts: starke Mopeds nimmt er frueher vom Gas
	var hoch: bool = bike.st.wheelie and (absf(fehler) > 0.06 or absf(float(werte[-1])) > 0.35)      # Vorderrad oben und er muss lenken: kurz vom Gas
	return {gas = 1.0 if tempo_ist + zieht * 0.7 < ziel - 0.3 and not hoch else 0.0, bremse = 1.0 if tempo_ist > ziel + 0.5 and tempo_ist > 1.0 else 0.0, lenk = float(nun)}

func _messen(q: Vector2) -> void:
	if _letzter != Vector2.INF: weg += q.distance_to(_letzter)
	_letzter = q; var b := 1e9
	for i in range(k, mini(k + 12, p.size())): var d := q.distance_squared_to(p[i]); if d < b: b = d; k = i
	if k >= p.size() - 3: fertig = true
	var a := p[maxi(k - 1, 0)]; var c := p[mini(k + 1, p.size() - 1)]; var ab := (q - a).cross((c - a).normalized()) * -1.0
	werte.append(ab); _summe += absf(ab); _n += 1; if absf(ab) > groesste: groesste = absf(ab); wo = q
func mittel() -> float: return _summe / maxi(_n, 1)

func druecken(d: Dictionary) -> void:
	for a: Array in [[&"gas", d.gas], [&"bremse", d.bremse], [&"rechts", maxf(d.lenk, 0.0)], [&"links", maxf(-d.lenk, 0.0)]]:
		if a[1] > 0.5: Input.action_press(a[0])
		else: Input.action_release(a[0])
func loslassen() -> void: for a in [&"gas", &"bremse", &"rechts", &"links"]: Input.action_release(a)
