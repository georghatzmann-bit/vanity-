extends RefCounted
## ZUR GARAGE: Schnellreise zur eigenen Werkstatt (Spaetschicht). Karte und Handy fragen beide nur hier, damit Preis und Regeln ueberall gleich sind.
##   preis() 0 allein, 15 online  ·  preis_text() "kostenlos" | "15 €"  ·  grund() "" = geht, sonst ein Satz fuer den Spieler  ·  los(ui) zahlt, blendet ab, stellt das Moped vor das Tor
## Faehrt das Moped nicht mehr (Panne, Kolben klemmt, Tank leer), gibt es keine Schnellreise: dafuer sind Flicken, Pannenhilfe und Kanister da. Beides geht am Handy immer, auch ohne Geld.
## Nicht waehrend Verfolgung oder Kontrolle, nicht im Sturz, nicht zu Fuss. Auftrag: nur gesperrt, was nicht mitreisen darf (haelt_fest): Ladung, Leihmoped, ein laufendes Rennen. Mit Tricks, Fotos, Geschichte oder auf dem Weg zum Start darf man heim.
const Orte := preload("res://scripts/ui/orte.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const ONLINE := 15
const VOR_HAUS := "Hier wohnst du. Vor dem Tor geht deine Garage auf."
const Zuhause := preload("res://scripts/shop/zuhause.gd")
## Wer sich ein Haus ausgesucht hat, faehrt dorthin nach Hause. Alle anderen haben den Schuppen, sobald sie ihn gefunden haben
static func id() -> String: return Zuhause.ZONE if Zuhause.da() else "werkstatt"
static func hat() -> bool: return Zuhause.da() or Orte.entdeckt("werkstatt")
static func ziel() -> Vector2: return Zuhause.ort() if Zuhause.da() else ort()
static func _baum() -> SceneTree: return Engine.get_main_loop() as SceneTree
static func _schicht() -> Node3D: return _baum().get_first_node_in_group("spaetschicht") as Node3D
static func online() -> bool: var n := _baum().get_first_node_in_group("net"); return n != null and n.get("online") == true
static func preis() -> int: return ONLINE if online() else 0
static func preis_text() -> String: return "%d €" % preis() if preis() > 0 else "kostenlos"
## Genau vor dem Tor. Alle, die jemanden zum Schuppen fuehren (Handy, Karte, Geschichte), nehmen diesen Punkt: 5 m daneben geht das Tor auf Hupen nicht auf (spaetschicht.gd _nah)
static func ort() -> Vector2:
	var s := _schicht(); if s: var v: Vector3 = s._welt(Vector3(0, 0, 4.7)).origin; return Vector2(v.x, v.z)
	return Vector2(514.15, -1225.24)          # ohne Schuppen in der Welt: derselbe Punkt als Zahl
## Was man dort tun muss. Geht als dritter Wert an hud.setze_ziel; bei der Ankunft fragt hud.gd noch einmal, denn dann kann man zu Fuss sein oder das Tor schon offen
static func hupen() -> String:
	if Game.zu_fuss(): return "Zu Fuß kannst du nicht hupen. Komm mit dem Moped her."
	if _schicht() and _schicht().zustand != 0: return "Das Tor geht schon auf. Fahr rein."
	return "Hup zweimal [%s], dann geht das Tor auf." % Eingabe.label("hupe", Z.gamepad)
static func grund() -> String:
	var p: Variant = Game.player; if _schicht() == null and not Zuhause.da() or not is_instance_valid(p) or not (p as Node3D).is_inside_tree(): return "Das geht gerade nicht."
	if not hat(): return "Die Werkstatt musst du erst finden."
	if _schicht() and (_schicht().get("_haelt") or _schicht().zustand != 0 and p.global_position.y < 0.0): return "Fahr erst aus dem Schuppen raus." if Zuhause.da() else "Du bist schon da."
	if p.st.crashed: return "Steh erst wieder auf."
	if Game.faehrt_mit(): return "Steig erst ab."
	if Game.zu_fuss(): return "Steig erst auf dein Moped."
	var pa := panne(); if pa != "": return pa
	var h := _baum().get_first_node_in_group("hud"); var w: Variant = Game.world; var pol: Variant = w.sys.get("police") if is_instance_valid(w) and w.get("sys") is Dictionary else null
	if h and int(h._stufe) > 0 or is_instance_valid(pol) and pol.has_method("aktiv") and pol.aktiv(): return "Nicht, solange die Polizei etwas von dir will."
	if h: var fest := haelt_fest(h.auftrag); if fest != "": return fest
	if Vector2(p.global_position.x, p.global_position.z).distance_to(ziel()) < (12.0 if Zuhause.da() else 30.0): return "Du bist schon da."
	if int(Game.state.get("money", 0)) < preis(): return "Dafür fehlt dir das Geld."
	return ""
## Werkstatt aus dem Pausenmenue: geht ueberall, auch online (vorher musste man dafuer ins Hauptmenue, und die Runde war zu Ende). "" = ja, sonst ein Satz fuer den Spieler
static func werkstatt() -> String:
	var p: Variant = Game.player; if not is_instance_valid(p) or not (p as Node3D).is_inside_tree(): return "Das geht gerade nicht."
	if p.st.crashed: return "Steh erst wieder auf."
	if Game.zu_fuss(): return "Steig erst auf dein Moped."
	if p.st.airborne: return "Komm erst wieder auf den Boden."
	var h := _baum().get_first_node_in_group("hud"); var w: Variant = Game.world; var pol: Variant = w.sys.get("police") if is_instance_valid(w) and w.get("sys") is Dictionary else null
	if h and int(h._stufe) > 0 or is_instance_valid(pol) and pol.has_method("aktiv") and pol.aktiv(): return "Nicht, solange die Polizei etwas von dir will."
	var a: Dictionary = h.auftrag if h else {}; if a.is_empty(): return ""
	if a.has("leih") or str(a.get("quelle", "")) == "probefahrt" or str(a.get("quelle", "")) == "jobs" and load("res://scripts/jobs/arten.gd").art(str(a.get("art", ""))).has("leih"): return "Bring erst das Leihmoped zurück."
	return "Fahrt erst eure Runde zu Ende." if str(a.get("quelle", "")) == "netz" else ""
## Rollt das Moped noch, wird es gleich hier hingestellt: Umbauen geht nur im Stand
static func abstellen() -> void:
	var p: Variant = Game.player; if absf(p.st.speed) > 0.4: p.teleport(p.global_position + Vector3.UP * .05, atan2(p.global_basis.z.x, p.global_basis.z.z))
## "" = das Moped faehrt, sonst warum nicht und was hilft
static func panne() -> String:
	var p: Variant = Game.player; if not is_instance_valid(p): return ""
	if float(p.st.tank) == 0.0: return "Dein Tank ist leer."
	var v: Variant = p.get("verschleiss"); if is_instance_valid(v) and v.has_method("baustelle") and not v.baustelle().is_empty(): return "Dein Moped ist noch nicht fertig."
	if not is_instance_valid(v) or not v.has_method("laeuft") or not v.laeuft(): return ""
	if float(p.klemmer) > 0.0: return "Der Motor klemmt. Lass ihn erst abkühlen."
	return "Dein Moped fährt nicht." if v.liegen() else ""
## Statt der Schnellreise: abschleppen lassen. {} = hier nicht noetig oder nicht moeglich, sonst {preis}. Ohne fahrbereites Moped und zu Fuss, dich nehmen sie mit
static func hilfe() -> Dictionary:
	var p: Variant = Game.player; if not is_instance_valid(p) or not hat() or Game.state.has("verwahrt") and Game.zu_fuss(): return {}
	var v: Variant = p.get("verschleiss"); if not is_instance_valid(v) or not v.has_method("abschleppen") or not v.laeuft() or p.get("klemmer") != 0.0: return {}
	var h := _baum().get_first_node_in_group("hud"); if h and int(h._stufe) > 0: return {}
	if panne() == "" and (not Game.zu_fuss() or h and haelt_fest(h.auftrag) != ""): return {}
	return {preis = v.kosten_abschleppen()}
static func abschleppen() -> bool: return Game.player.verschleiss.abschleppen()
const LADUNG := ["torte", "pommes"]; const LAUFT := ["rennen", "zeit", "tempo", "ziel_wheelie", "flucht", "versteck"]          ## Missionen (missions/katalog.gd art): mit Ladung · hier zaehlt der Weg, heimreisen waere geschummelt
## a = Auftrag aus hud.gd (jobs, wetten, missions, probefahrt, net/modus). "" = darf mit nach Hause, sonst der Satz, warum nicht
static func haelt_fest(a: Dictionary) -> String:
	if a.is_empty(): return ""
	var typ := str(a.get("typ", "")); var art := str(a.get("art", ""))
	if a.get("wette", false): return "Fahr erst deine Wette zu Ende."
	if str(a.get("id", "")) == "kap4" and int(a.get("schritt", 0)) >= 1: return "Bring erst deine Ladung ans Ziel."          # Geschichte: ab da stehen die Kisten fuer die Feuerwehr drauf
	match str(a.get("quelle", "")):
		"netz": return "Fahrt erst eure Runde zu Ende."
		"missionen": return "Bring erst deine Ladung ans Ziel." if typ in LADUNG else "Fahr erst deine Mission zu Ende." if typ in LAUFT else ""
		"jobs":
			var d: Dictionary = load("res://scripts/jobs/arten.gd").art(art); if d.has("leih"): return "Bring erst das Leihmoped ans Ziel."
			return "" if d.has("foto") else "Bring erst deine Ladung ans Ziel."
	return "Bring erst das Leihmoped zurück." if a.has("leih") or str(a.get("quelle", "")) == "probefahrt" else "Bring erst deinen Auftrag zu Ende."
static func los(ui: Node) -> bool:
	var g := grund(); if g != "": Events.toast.emit("Zur Garage", g, "warn"); return false
	var k := preis(); var e := _baum().get_first_node_in_group("economy"); if k > 0 and (e == null or not e.bezahle(k, "Zur Garage", "fahrt")): return false
	ui.abblende(_hin.bind(ui)); return true
## Es ist dunkel: Moped vor das Tor, Nase zum Tor. Steht da schon ein Freund, daneben (spaet_netz.ausfahrt)
static func _hin(ui: Node) -> void:
	ui.schliesse_alle(); ui.hud.setze_ziel(Vector2.INF); var p: Variant = Game.player; var s := _schicht()
	if is_instance_valid(p) and Zuhause.da(): var h := Zuhause.platz(Zuhause.andere()); var o: Vector2 = h[0]; p.teleport(Vector3(o.x, load("res://scripts/jobs/strecke.gd").hoehe(o) + .06, o.y), h[1]); for i in 12: await _baum().physics_frame
	if not is_instance_valid(p) or s == null or Zuhause.da(): return
	var x: Transform3D = s._welt(s.netz.ausfahrt(true), s.rahmen.basis); p.teleport(Vector3(x.origin.x, s._boden(x.origin) + .06, x.origin.z), s._gier(x.basis)); for i in 12: await _baum().physics_frame
