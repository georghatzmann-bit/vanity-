extends Node
## ALLES, WAS WÄHREND EINES LAUFS DRAUSSEN PASSIERT, auf meinem Rechner: Ampel und Linien stehen, die Straße ist leer, wir fahren durcheinander durch, die Reifen sind warm oder kalt.
##   auf(ort, lang) · ab()        ab() räumt alles weg und darf immer gerufen werden
##   takt(dt, laeufer)            laeufer = Weltpunkte der beiden Fahrer
##   durch(nr, an)                Mitspieler nr ist für mich Luft
##   warm(b, dt, zaehlt) · kalt(b)   Reifenwärme 0 bis 2, wirkt auf den Grip hinten
const Strecken := preload("res://scripts/rennen/strecken.gd")
const Ampel := preload("res://scripts/rennen/ampel.gd")
const Strasse := preload("res://scripts/life/strasse_frei.gd")
var ampel: Node3D; var ort := ""; var lang := 402; var waerme := 0.0; var frei := true; var _hin := Strasse.new(); var _her := Strasse.new(); var _t := 0.0; var _durch := []; var _bike: Node = null; var geraeumt := 0
func _leben() -> Node: var l: Variant = Game.world.sys.get("life") if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; return l if is_instance_valid(l) and (l as Node).has_method("autos") else null
func auf(o: String, l: int) -> void:
	ab(); ort = o; lang = l; _t = 0.0; geraeumt = 0; ampel = Ampel.new(); ampel.name = "Startampel"; add_child(ampel); ampel.stelle(o, l); var lb := _leben()
	if lb and lb.verkehr is Node:
		var hin := PackedVector2Array(); var her := PackedVector2Array(); var bis := lang + 150
		for s in range(-30, bis, 6): hin.append(Strecken.punkt(o, s, 1.7)); her.insert(0, Strecken.punkt(o, s, -1.7))
		_hin.an(lb.verkehr, hin, Strecken.ri(o, 0.0), 0.0); _her.an(lb.verkehr, her, -Strecken.ri(o, float(lang)), 0.0)
	_raeumen(true)
func ab() -> void:
	_hin.aus(); _her.aus(); for nr: int in _durch.duplicate(): durch(nr, false)
	kalt(); if is_instance_valid(ampel): ampel.queue_free()
	ampel = null; ort = ""
func takt(dt: float, _laeufer := []) -> void:
	if ort == "": return
	_t -= dt; if _t > 0.0: return
	_t = .2; var a: bool = _hin.takt(true); var b: bool = _her.takt(true); frei = _raeumen(false) and a and b
	var m := get_tree().get_first_node_in_group("missions"); var pol: Node = m.polizei() if m and m.has_method("polizei") else null
	if is_instance_valid(pol) and pol.get("_ruhe") is float: pol.set("_ruhe", maxf(float(pol.get("_ruhe")), 1.0))          # abgesperrt: hier misst und jagt gerade keiner
## Wer noch auf der Strecke steht oder fährt, ist weg. Im Auslauf nur, wer nicht zu sehen ist
func _raeumen(alles: bool) -> bool:
	var l := _leben(); var leer := true; if l == null: return true
	for a: Variant in (l.autos() as Array).duplicate():
		var q := Strecken.lage(ort, Vector2(a.p.x, a.p.z)); if q.x < -34.0 or q.x > lang + 190.0 or absf(q.y) > 5.0: continue
		if alles or q.x < lang + 40.0 or not l.verkehr._sichtbar(a.p): l.weg(a); geraeumt += 1
		else: leer = false
	return leer
func durch(nr: int, an: bool) -> void:
	var n := get_tree().get_first_node_in_group("net"); var kn: Variant = n.players[nr].get("knoten") if n and n.players.has(nr) else null
	if an and not nr in _durch: _durch.append(nr)
	if not an: _durch.erase(nr)
	if is_instance_valid(kn) and kn.has_method("halle_setze"):
		if an: kn.halle_setze(&"rennen", 3)
		else: kn.halle_frei(&"rennen")

# ------------------------------------------------------------------ Reifen
## Kalt 1,00. Nach vier, fünf Sekunden Burnout am besten (1,06), zu lange gequalmt schmiert er (0,97)
static func haft(w: float) -> float: return lerpf(1.0, 1.06, smoothstep(0.0, .8, w)) if w <= 1.2 else lerpf(1.06, .97, smoothstep(1.2, 2.0, w))
static func wort(w: float) -> String: return "kalt" if w < .35 else ("lauwarm" if w < .8 else ("warm" if w <= 1.25 else "zu heiß"))
func warm(b: Node, dt: float) -> void:
	if not is_instance_valid(b) or not b.get("p") is Dictionary or b.get("wr") == null or not (b.p as Dictionary).has("haft_h"): return
	_bike = b; waerme = clampf(waerme + (dt / 5.0 if bool(b.get("_bo_an")) else -dt / 25.0), 0.0, 2.0); b.wr.haft = float(b.p.haft_h) * haft(waerme)
func kalt() -> void:
	waerme = 0.0; if is_instance_valid(_bike) and _bike.get("wr") != null and _bike.get("p") is Dictionary: _bike.wr.haft = float(_bike.p.get("haft_h", 1.0))
	_bike = null
func _exit_tree() -> void: ab()
