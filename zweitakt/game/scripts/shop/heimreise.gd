extends RefCounted
## ZUR GARAGE: Schnellreise zur eigenen Werkstatt (Spaetschicht). Karte und Handy fragen beide nur hier, damit Preis und Regeln ueberall gleich sind.
##   preis() 0 allein, 15 online  ·  preis_text() "kostenlos" | "15 €"  ·  grund() "" = geht, sonst ein Satz fuer den Spieler  ·  los(ui) zahlt, blendet ab, stellt das Moped vor das Tor
## Nicht waehrend Verfolgung oder Kontrolle, nicht mit Auftrag (jeder Auftrag hat Ladung oder ein Leihmoped, sonst kaeme man umsonst zum Abholen), nicht im Sturz, nicht zu Fuss.
const Orte := preload("res://scripts/ui/orte.gd")
const ONLINE := 15
static func _baum() -> SceneTree: return Engine.get_main_loop() as SceneTree
static func _schicht() -> Node3D: return _baum().get_first_node_in_group("spaetschicht") as Node3D
static func online() -> bool: var n := _baum().get_first_node_in_group("net"); return n != null and n.get("online") == true
static func preis() -> int: return ONLINE if online() else 0
static func preis_text() -> String: return "%d €" % preis() if preis() > 0 else "kostenlos"
static func ort() -> Vector2:
	var s := _schicht(); if s: var v: Vector3 = s._welt(Vector3(0, 0, 4.7)).origin; return Vector2(v.x, v.z)
	return Vector2(518, -1219)
static func grund() -> String:
	var p: Variant = Game.player; if _schicht() == null or not is_instance_valid(p) or not (p as Node3D).is_inside_tree(): return "Das geht gerade nicht."
	if not Orte.entdeckt("werkstatt"): return "Die Werkstatt musst du erst finden."
	if _schicht().get("_haelt") or _schicht().zustand != 0 and p.global_position.y < 0.0: return "Du bist schon da."
	if p.st.crashed: return "Steh erst wieder auf."
	if Game.zu_fuss(): return "Steig erst auf dein Moped."
	var h := _baum().get_first_node_in_group("hud"); var w: Variant = Game.world; var pol: Variant = w.sys.get("police") if is_instance_valid(w) and w.get("sys") is Dictionary else null
	if h and int(h._stufe) > 0 or is_instance_valid(pol) and pol.has_method("aktiv") and pol.aktiv(): return "Nicht, solange die Polizei etwas von dir will."
	if h and not (h.auftrag as Dictionary).is_empty(): return "Bring erst deinen Auftrag zu Ende."
	if Vector2(p.global_position.x, p.global_position.z).distance_to(ort()) < 30.0: return "Du bist schon da."
	if int(Game.state.get("money", 0)) < preis(): return "Dafür fehlt dir das Geld."
	return ""
static func los(ui: Node) -> bool:
	var g := grund(); if g != "": Events.toast.emit("Zur Garage", g, "warn"); return false
	var k := preis(); var e := _baum().get_first_node_in_group("economy"); if k > 0 and (e == null or not e.bezahle(k, "Zur Garage", "fahrt")): return false
	ui.abblende(_hin.bind(ui)); return true
## Es ist dunkel: Moped vor das Tor, Nase zum Tor. Steht da schon ein Freund, daneben (spaet_netz.ausfahrt)
static func _hin(ui: Node) -> void:
	ui.schliesse_alle(); ui.hud.setze_ziel(Vector2.INF); var p: Variant = Game.player; var s := _schicht(); if not is_instance_valid(p) or s == null: return
	var x: Transform3D = s._welt(s.netz.ausfahrt(true), s.rahmen.basis); p.teleport(Vector3(x.origin.x, s._boden(x.origin) + .06, x.origin.z), s._gier(x.basis)); for i in 12: await _baum().physics_frame
