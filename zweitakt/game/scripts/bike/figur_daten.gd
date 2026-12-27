extends RefCounted
## DEIN CHARAKTER (0.2.3): was man waehlen kann und was davon gueltig ist. Bildschirm: ui/figur.gd, anziehen: rider.gd aussehen(), ueber das Netz: net/paket.gd.
##   pruefe(d) -> vollstaendiges, sauberes Dictionary (Spielstand und Netz) · da() = schon einmal gemacht · nimm(d) = speichern und anziehen
const SEHR := {helm_art = ["integral", "jet"], visier = ["dunkel", "klar", "gold", "blau"], lack = ["glanz", "matt", "metallic"], haut = ["hell", "mittel", "braun", "dunkel"], haare = ["braun", "schwarz", "blond", "rot", "grau"]}
const STOFF := ["jacke", "hose", "handschuhe", "helm", "helm2"]          ## "" = wie von Haus aus, sonst "#rrggbb"
const HAUT := {hell = Color(1, 1, 1), mittel = Color(.90, .82, .76), braun = Color(.70, .57, .48), dunkel = Color(.47, .36, .30)}
const HAARE := {braun = [Color(.170, .115, .080), Color(.33, .235, .165)], schwarz = [Color(.030, .028, .030), Color(.085, .080, .085)], blond = [Color(.42, .31, .18), Color(.78, .62, .40)], rot = [Color(.30, .11, .045), Color(.62, .27, .11)], grau = [Color(.30, .30, .30), Color(.66, .66, .65)]}
static func farbe(x: Variant) -> bool: return x is String and x.length() == 7 and x[0] == "#" and (x as String).substr(1).is_valid_hex_number()
static func pruefe(d: Variant) -> Dictionary:
	var o := {}; var q: Dictionary = d if d is Dictionary else {}
	for k: String in SEHR: var w: Variant = q.get(k); o[k] = w if w is String and w in SEHR[k] else SEHR[k][0]
	for k: String in STOFF: o[k] = str(q[k]).to_lower() if farbe(q.get(k)) else ""
	o.matt = o.lack == "matt"; o.metallic = o.lack == "metallic"; return o
## Ueber den Baum geholt, nicht beim Namen: die Pruefstaende (dev/) laden diese Datei, bevor es Game gibt
static func _spiel(n: String) -> Node: var b := Engine.get_main_loop() as SceneTree; return b.root.get_node_or_null(n) if b else null
static func da() -> bool: var g := _spiel("Game"); return g != null and g.eigen("figur") is Dictionary
static func nimm(d: Dictionary) -> void: var f := pruefe(d); var g := _spiel("Game"); g.eigen_setzen("helm", f.helm_art); g.eigen_setzen("figur", f); _spiel("Events").bike_config_changed.emit()
