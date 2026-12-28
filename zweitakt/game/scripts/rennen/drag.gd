extends RefCounted
## EIN LAUF EINES FAHRERS: reine Rechnung, kein Knoten. Gemessen wird das Vorderrad.
##   var l := Drag.new(402);  l.gruen = ms (Zeitpunkt der grünen Lampe auf der eigenen Uhr, INF = noch keiner)
##   l.takt(ms, s, v) -> Array   je Physik-Takt; meldet "frueh", "reaktion", "m18", "m201", "m402", "ziel" im Takt, in dem es passiert
##   l.vor / l.steht             Lampen "Vorstart" und "Start". l.z = {reaktion, m18, m201, m402, gesamt, kmh}: Zeiten in Sekunden ab dem Losrollen, gesamt ab Grün
## Wie auf einer echten Strecke läuft die Uhr erst, wenn das Vorderrad ein Stück gerollt ist (ROLLEN). Davor gemessene Zeit ist die Reaktion.
const ROLLEN := .18                          ## m, die das Vorderrad rollen darf, bevor die Uhr läuft
const VORSTART := -.60                       ## ab hier brennt die erste Lampe
const START := -.12                          ## ab hier die zweite: jetzt steht man richtig
const Strecken := preload("res://scripts/rennen/strecken.gd")
var lang := 402; var gruen := INF; var z := {}; var vor := false; var steht := false; var frueh := false; var fertig := false
var s := 0.0; var v := 0.0; var los := -1.0; var _t := -1.0; var _s := 0.0; var _v := 0.0
func _init(l := 402) -> void: lang = l
func marken() -> Array: return [18, 201] if lang <= 201 else [18, 201, 402]
func takt(ms: float, s_neu: float, v_neu: float) -> Array:
	var o := []; var t0 := _t; var s0 := _s; var v0 := _v; _t = ms; _s = s_neu; _v = v_neu; s = s_neu; v = v_neu
	vor = s >= VORSTART and s <= ROLLEN; steht = s >= START and s <= ROLLEN and absf(v_neu) < .5
	if t0 < 0.0 or fertig or frueh: return o
	if los < 0.0:
		if s0 <= ROLLEN and s > ROLLEN:
			var t := Strecken.quer_zeit(t0, s0, ms, s, ROLLEN)
			if gruen == INF: return o
			z.reaktion = (t - gruen) / 1000.0; frueh = t < gruen; o.append("frueh" if frueh else "reaktion"); if not frueh: los = t
		return o
	for m: int in marken():
		var k := "m%d" % m; if z.has(k) or s < m: continue
		var t := Strecken.quer_zeit(t0, s0, ms, s, m); z[k] = (t - los) / 1000.0; o.append(k)
		if m == lang: z.gesamt = (t - gruen) / 1000.0; z.kmh = lerpf(v0, v, clampf((m - s0) / maxf(.001, s - s0), 0.0, 1.0)) * 3.6; fertig = true; o.append("ziel")
	return o
## Wer gewinnt? a und b sind z-Tabellen. -1 = a, 1 = b, 0 = genau gleich. Es zählt die Zeit ab Grün: Wer besser reagiert, kann mit dem schwächeren Moped gewinnen
static func vergleich(a: Dictionary, b: Dictionary) -> int: var d := float(a.get("gesamt", INF)) - float(b.get("gesamt", INF)); return 0 if absf(d) < .0005 or is_nan(d) else (-1 if d < 0.0 else 1)
