extends Node
## ATTRAPPE fuer scripts/net/admin.gd: dieselbe Schnittstelle ohne Netz und ohne Wirkung. Fuer Bilder (dev/admin_ui_studio.gd) und den Klicktest (dev/test_admin_ui.gd)
signal geaendert()
signal befehl_da(id: String, d: Dictionary)
const BEFEHLE := preload("res://scripts/net/admin_liste.gd").BEFEHLE
signal abgelehnt(id: String, grund: String)
var echt := true; var fehlt := []          ## fehlt = Befehle, deren Knoten es nicht gibt
func bin_echt() -> bool: return echt
func moeglich() -> bool: return true
func gibt(id: String) -> bool: return BEFEHLE.has(id) and not id in fehlt
var recht := true; var frei := true; var ich := 1; var leute := [{nr = 1, name = "Max", ich = true, admin = true}]
var lauf := {}; var show := {}; var protokoll := []; var grund := ""          ## protokoll: alle Befehle in der Reihenfolge · grund: so antwortet der naechste Befehl
const PROBE := "PROBE"
func _init() -> void: add_to_group("admin"); process_mode = Node.PROCESS_MODE_ALWAYS
func darf() -> bool: return recht
func freigeschaltet() -> bool: return frei
func freischalten(code: String) -> String:
	if code.to_upper().replace("-", "").replace(" ", "") != PROBE: return "Der Code stimmt nicht."
	frei = true; recht = true; geaendert.emit(); return ""
func vergessen() -> void: frei = false; recht = false; geaendert.emit()
func befehl(id: String, ziel := 0, wert: Variant = null, sek := -1.0) -> String:
	protokoll.append(["befehl", id, ziel, wert]); if grund != "": var g := grund; grund = ""; return g
	var b: Dictionary = BEFEHLE.get(id, {}); if b.is_empty(): return "Den Befehl gibt es nicht."
	var s := sek if sek >= 0.0 else float(b.sek); if s > 0.0: lauf["%s/%d" % [id, ziel]] = {id = id, ziel = ziel, rest = s, wert = wert}
	if id == "kick": leute = leute.filter(func(q: Dictionary) -> bool: return q.nr != ziel)
	if id in ["admin_an", "admin_aus"]: gib(ziel, id == "admin_an")
	befehl_da.emit(id, {id = id, ziel = ziel, wert = wert, sek = s, von = ich, same = 7, ort = Vector3.ZERO}); geaendert.emit(); return ""
func stopp(id := "") -> String:
	protokoll.append(["stopp", 0, id]); for k: String in lauf.keys(): if id == "" or lauf[k].id == id: lauf.erase(k)
	geaendert.emit(); return ""
var laeuft_probe := []
func laeuft() -> Array[Dictionary]:
	if not laeuft_probe.is_empty(): var p: Array[Dictionary] = []; p.assign(laeuft_probe); return p
	var l: Array[Dictionary] = []; for k: String in lauf: l.append((lauf[k] as Dictionary).duplicate())
	return l
func admins() -> Array: return leute.filter(func(q: Dictionary) -> bool: return q.admin).map(func(q: Dictionary) -> int: return q.nr)
func gib(nr: int, an: bool) -> void:
	for q: Dictionary in leute: if q.nr == nr: q.admin = an
	geaendert.emit()
func spieler() -> Array: return leute.map(func(q: Dictionary) -> Dictionary: return q.duplicate())
func meint_mich(d: Dictionary) -> bool: return int(d.get("ziel", 0)) in [0, ich]
func show_an(minuten: float, vorlauf_s: float, liste: Array) -> String:
	protokoll.append(["show_an", minuten, vorlauf_s, liste]); show = {phase = "vorlauf", rest = vorlauf_s, naechstes = 0.0, was = "", minuten = minuten}; geaendert.emit(); return ""
func show_aus() -> String:
	protokoll.append(["show_aus"]); if not show.is_empty(): show.phase = "aus"; show.rest = 6.0; show.was = ""
	geaendert.emit(); return ""
func show_stand() -> Dictionary: return show
func _process(dt: float) -> void:
	for k: String in lauf.keys(): lauf[k].rest -= dt; if lauf[k].rest <= 0.0: lauf.erase(k); geaendert.emit()
	if show.is_empty(): return
	show.rest -= dt; show.naechstes = maxf(0.0, show.naechstes - dt)
	if show.rest > 0.0: return
	if show.phase == "vorlauf": show.phase = "an"; show.rest = show.minuten * 60.0; show.naechstes = 12.0; show.was = "geldregen"
	elif show.phase == "an": show.phase = "aus"; show.rest = 6.0; show.was = ""
	else: show = {}
	geaendert.emit()
